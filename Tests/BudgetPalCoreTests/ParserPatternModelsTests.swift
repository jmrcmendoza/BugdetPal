import XCTest
@testable import BudgetPalCore

final class ParserPatternModelsTests: XCTestCase {
    func testApprovedPatternMatchesSenderAndExtractsBillProposal() throws {
        let receivedAt = try date("2026-05-10T00:00:00Z")
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: "message-1",
            internalDate: receivedAt,
            senderDomain: "utility.example",
            subjectHash: "subject"
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: "billing@utility.example",
            subject: "Monthly statement",
            receivedAt: receivedAt,
            snippet: "Your statement is ready"
        )
        let pattern = try ParserPattern(
            match: ParserPatternMatch(
                provider: .gmail,
                senderDomain: "utility.example",
                subjectKeywords: ["statement"],
                bodyKeywords: ["amount payable"],
                countryCode: "PH",
                currencyCode: "PHP"
            ),
            extraction: ParserPatternExtraction(
                recordKind: .bill,
                amountLabel: "Amount payable",
                dateLabel: "Payment deadline",
                payeeFallback: "Utility Provider",
                categoryHint: "Utilities"
            ),
            source: .community,
            approvalState: .approved,
            confidence: 0.88,
            createdAt: receivedAt,
            updatedAt: receivedAt
        )

        let proposal = try XCTUnwrap(ParserPatternEngine.apply(
            patterns: [pattern],
            candidate: candidate,
            content: try EmailMessageContent(bodyText: "Amount payable: PHP 1,234.56\nPayment deadline: 2026-05-20")
        ))

        XCTAssertEqual(proposal.kind, .bill)
        XCTAssertEqual(proposal.parserIdentifier, "parser-pattern-v1")
        XCTAssertEqual(proposal.amount?.amount, Decimal(string: "1234.56"))
        XCTAssertEqual(proposal.amount?.currencyCode, "PHP")
        XCTAssertEqual(proposal.dueDate.map(isoString), "2026-05-20T00:00:00Z")
        XCTAssertEqual(proposal.merchantOrPayee, "Utility Provider")
        XCTAssertEqual(proposal.categoryHint, "Utilities")
        XCTAssertFalse(proposal.isTrustedFinancialState)
    }

    func testPatternValidationRejectsSensitiveOrRawLookingValues() throws {
        XCTAssertThrowsError(try ParserPatternMatch(
            provider: .gmail,
            senderDomain: "billing.example",
            bodyKeywords: ["Account number 12345678"]
        )) { error in
            XCTAssertEqual(error as? ParserPatternError, .unsafePatternContent)
        }

        XCTAssertThrowsError(try ParserPatternExtraction(
            recordKind: .expense,
            amountLabel: "Total: $42.50",
            dateLabel: "Date",
            payeeFallback: "Market"
        )) { error in
            XCTAssertEqual(error as? ParserPatternError, .unsafePatternContent)
        }

        XCTAssertThrowsError(try ParserPatternMatch(
            provider: .gmail,
            senderDomain: "person@example.com"
        )) { error in
            XCTAssertEqual(error as? ParserPatternError, .unsafePatternContent)
        }
    }

    func testContributionCandidateCreatesPendingSanitizedSubmission() throws {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: "raw-provider-message-id",
            internalDate: try date("2026-05-10T00:00:00Z"),
            senderDomain: "receipts.example",
            subjectHash: "subject"
        )
        let proposal = try ProposedFinancialRecord(
            kind: .expense,
            source: source,
            parserIdentifier: "deterministic-v1",
            amount: Money(amount: 50, currencyCode: "PHP"),
            occurredAt: try date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "Receipt Provider",
            categoryHint: "Shopping",
            confidence: ParserConfidence(score: 0.64)
        )

        let submission = try XCTUnwrap(ParserPatternEngine.contributionCandidate(from: proposal))

        XCTAssertEqual(submission.pattern.approvalState, .pending)
        XCTAssertEqual(submission.pattern.source, .userSubmitted)
        XCTAssertEqual(submission.pattern.match.senderDomain, "receipts.example")
        XCTAssertEqual(submission.pattern.match.currencyCode, "PHP")
        XCTAssertEqual(submission.pattern.extraction.categoryHint, "Shopping")
        XCTAssertFalse(String(describing: submission).contains("raw-provider-message-id"))
    }

    private func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }

    private func isoString(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
