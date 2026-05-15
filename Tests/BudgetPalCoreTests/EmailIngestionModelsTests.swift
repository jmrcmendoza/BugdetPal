import XCTest
@testable import BudgetPalCore

final class EmailIngestionModelsTests: XCTestCase {
    func testDefinesGmailConsentPolicyWithReadOnlyScope() {
        let policy = GmailConsentPolicy()

        XCTAssertEqual(policy.requiredScopes, [.profile, .email, .gmailReadonly])
        XCTAssertTrue(policy.inAppExplanation.contains("boundaries you choose"))
        XCTAssertTrue(policy.disconnectExplanation.contains("removes stored token state"))
    }

    func testValidatesUserControlledSyncBoundaries() throws {
        let startDate = try date("2026-05-01T00:00:00Z")
        let endDate = try date("2026-05-08T00:00:00Z")

        let boundary = try EmailSyncBoundary(
            startDate: startDate,
            endDate: endDate,
            includedLabelIDs: ["INBOX"],
            excludedLabelIDs: ["TRASH", "SPAM"],
            providerQuery: "newer_than:7d (receipt OR invoice OR payment)",
            maxMessages: 100
        )

        XCTAssertEqual(boundary.includedLabelIDs, ["INBOX"])
        XCTAssertEqual(boundary.excludedLabelIDs, ["TRASH", "SPAM"])
        XCTAssertEqual(boundary.maxMessages, 100)

        XCTAssertThrowsError(
            try EmailSyncBoundary(startDate: endDate, endDate: startDate)
        ) { error in
            XCTAssertEqual(error as? EmailIngestionValidationError, .invalidSyncBoundary)
        }

        XCTAssertThrowsError(
            try EmailSyncBoundary(startDate: startDate, endDate: endDate, maxMessages: 0)
        ) { error in
            XCTAssertEqual(error as? EmailIngestionValidationError, .invalidSyncBoundary)
        }
    }

    func testCreatesUntrustedProposedRecordFromEmailSource() throws {
        let internalDate = try date("2026-05-06T10:00:00Z")
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: "gmail-message-1",
            internalDate: internalDate,
            senderDomain: "merchant.example",
            subjectHash: "subject-hash"
        )
        let confidence = try ParserConfidence(score: 0.82, reasons: ["amount-pattern", "receipt-keyword"])

        let proposal = try ProposedFinancialRecord(
            kind: .expense,
            source: source,
            parserIdentifier: "deterministic-receipt-v1",
            amount: Money(amount: 42.35),
            occurredAt: internalDate,
            merchantOrPayee: "Merchant",
            categoryHint: "Shopping",
            confidence: confidence
        )

        XCTAssertEqual(proposal.reviewState, .pending)
        XCTAssertFalse(proposal.isTrustedFinancialState)
        XCTAssertEqual(proposal.source.stableMessageFingerprint, "gmail:account-hash:gmail-message-1")
    }

    func testRejectsInvalidProposedRecordFields() throws {
        let source = try source(messageID: "message")

        XCTAssertThrowsError(try ParserConfidence(score: 1.2)) { error in
            XCTAssertEqual(error as? EmailIngestionValidationError, .invalidConfidence)
        }

        XCTAssertThrowsError(
            try ProposedFinancialRecord(
                kind: .bill,
                source: source,
                parserIdentifier: " ",
                confidence: try ParserConfidence(score: 0.5)
            )
        ) { error in
            XCTAssertEqual(error as? EmailIngestionValidationError, .emptyParserIdentifier)
        }

        XCTAssertThrowsError(
            try EmailMessageSourceReference(
                provider: .gmail,
                accountIdentifierHash: "",
                messageID: "message",
                internalDate: Date()
            )
        ) { error in
            XCTAssertEqual(error as? EmailIngestionValidationError, .emptyAccountIdentifierHash)
        }
    }

    func testDuplicateDetectorMatchesStableSourceOrFinancialFingerprint() throws {
        let firstDate = try date("2026-05-06T10:00:00Z")
        let first = try proposal(
            source: source(messageID: "gmail-message-1", internalDate: firstDate),
            amount: Money(amount: 19.99),
            occurredAt: firstDate,
            merchantOrPayee: "Streaming Service"
        )
        let sameSource = try proposal(
            source: source(messageID: "gmail-message-1", internalDate: firstDate),
            amount: Money(amount: 29.99),
            occurredAt: firstDate,
            merchantOrPayee: "Different Merchant"
        )
        let sameFinancialFields = try proposal(
            source: source(messageID: "gmail-message-2", internalDate: firstDate),
            amount: Money(amount: 19.99),
            occurredAt: firstDate,
            merchantOrPayee: "streaming service"
        )
        let unique = try proposal(
            source: source(messageID: "gmail-message-3", internalDate: firstDate),
            amount: Money(amount: 8.50),
            occurredAt: firstDate,
            merchantOrPayee: "Coffee Shop"
        )

        XCTAssertTrue(try ProposedRecordDuplicateDetector.containsDuplicate(of: sameSource, in: [first]))
        XCTAssertTrue(try ProposedRecordDuplicateDetector.containsDuplicate(of: sameFinancialFields, in: [first]))
        XCTAssertFalse(try ProposedRecordDuplicateDetector.containsDuplicate(of: unique, in: [first]))
        XCTAssertTrue(
            try ProposedRecordDuplicateDetector.containsDuplicate(
                of: unique,
                in: [],
                confirmedSourceFingerprints: [unique.source.stableMessageFingerprint]
            )
        )
    }

    func testPrivacyDebugSummaryExcludesRawSenderSubjectAndSnippet() throws {
        let candidate = FinanceEmailCandidate(
            source: try source(
                messageID: "gmail-message-privacy",
                internalDate: try date("2026-05-06T10:00:00Z"),
                senderDomain: "bank.example"
            ),
            sender: "billing-alerts@bank.example",
            subject: "Your private card ending 1234 was charged",
            receivedAt: try date("2026-05-06T10:00:00Z"),
            snippet: "Raw email snippet with private balance",
            discoveryReasons: ["sender-domain", "payment-keyword"]
        )

        let summary = EmailIngestionPrivacy.redactedDebugSummary(for: candidate)

        XCTAssertTrue(summary.contains("bank.example"))
        XCTAssertTrue(summary.contains("payment-keyword"))
        XCTAssertFalse(summary.contains("billing-alerts@bank.example"))
        XCTAssertFalse(summary.contains(candidate.subject))
        XCTAssertFalse(summary.contains("private balance"))
    }

    func testDefinesRecoverableIngestionFailureStates() {
        XCTAssertEqual(
            Set([
                EmailSyncFailure.notConnected,
                .permissionDenied,
                .expiredToken,
                .quotaExceeded,
                .networkUnavailable,
                .noCandidatesFound,
                .parserFailed,
                .retryableProviderError
            ]),
            Set(EmailSyncFailure.allCases)
        )
    }

    func testMerchantWatchlistEntryNormalizesDomainAndDefaultsAllowedKinds() throws {
        let categoryID = UUID()
        let entry = try MerchantWatchlistEntry(
            senderDomain: "https://www.SteamPowered.com/",
            defaultCategoryID: categoryID
        )

        XCTAssertEqual(entry.senderDomain, "steampowered.com")
        XCTAssertEqual(entry.displayName, "steampowered.com")
        XCTAssertEqual(entry.defaultCategoryID, categoryID)
        XCTAssertEqual(entry.allowedRecordKinds, [.bill, .expense])
        XCTAssertTrue(entry.isEnabled)
    }

    func testMerchantWatchlistRejectsUnsafeDomainsAndUnsupportedKinds() throws {
        XCTAssertThrowsError(try MerchantWatchlistEntry(
            senderDomain: "receipts@steampowered.com",
            defaultCategoryID: UUID()
        )) { error in
            XCTAssertEqual(error as? EmailIngestionValidationError, .invalidMerchantWatchlistEntry)
        }

        XCTAssertThrowsError(try MerchantWatchlistEntry(
            senderDomain: "steampowered.com",
            defaultCategoryID: UUID(),
            allowedRecordKinds: [.income]
        )) { error in
            XCTAssertEqual(error as? EmailIngestionValidationError, .invalidMerchantWatchlistEntry)
        }
    }

    private func proposal(
        source: EmailMessageSourceReference,
        amount: Money,
        occurredAt: Date,
        merchantOrPayee: String
    ) throws -> ProposedFinancialRecord {
        try ProposedFinancialRecord(
            kind: .expense,
            source: source,
            parserIdentifier: "deterministic-receipt-v1",
            amount: amount,
            occurredAt: occurredAt,
            merchantOrPayee: merchantOrPayee,
            confidence: try ParserConfidence(score: 0.8)
        )
    }

    private func source(
        messageID: String,
        internalDate: Date = Date(),
        senderDomain: String = "merchant.example"
    ) throws -> EmailMessageSourceReference {
        try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: messageID,
            internalDate: internalDate,
            senderDomain: senderDomain,
            subjectHash: "subject-hash"
        )
    }

    private func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }
}
