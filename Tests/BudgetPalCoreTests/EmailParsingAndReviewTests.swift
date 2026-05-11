import XCTest
@testable import BudgetPalCore

final class EmailParsingAndReviewTests: XCTestCase {
    func testDeterministicParserCreatesProposalsFromMessyFixtures() throws {
        for fixture in try loadFixtures() {
            let receivedAt = try date("2026-05-08T00:00:00Z")
            let candidate = FinanceEmailCandidate(
                source: try source(messageID: fixture.name, internalDate: receivedAt),
                sender: fixture.sender,
                subject: fixture.subject,
                receivedAt: receivedAt,
                snippet: fixture.snippet,
                discoveryReasons: ["fixture"]
            )

            let proposal = try DeterministicEmailParser.parse(
                candidate: candidate,
                content: try EmailMessageContent(bodyText: fixture.body),
                now: receivedAt
            )

            XCTAssertEqual(proposal.kind.rawValue, fixture.expectedKind, fixture.name)
            XCTAssertEqual(proposal.amount?.amount, fixture.expectedAmount.flatMap(decimal), fixture.name)
            XCTAssertEqual(proposal.merchantOrPayee, fixture.expectedPayee, fixture.name)
            XCTAssertEqual((proposal.occurredAt ?? proposal.dueDate).map(isoString), fixture.expectedDate, fixture.name)
            XCTAssertEqual(proposal.reviewState, .pending, fixture.name)
            XCTAssertFalse(proposal.isTrustedFinancialState, fixture.name)
        }
    }

    func testReviewQueueFlagsLowConfidenceAndDuplicatesWithoutSaving() throws {
        let receivedAt = try date("2026-05-08T00:00:00Z")
        let candidate = FinanceEmailCandidate(
            source: try source(messageID: "ambiguous", internalDate: receivedAt),
            sender: "alerts@bank.example",
            subject: "Account notice",
            receivedAt: receivedAt,
            snippet: "A payment may be pending"
        )
        let proposal = try DeterministicEmailParser.parse(
            candidate: candidate,
            content: try EmailMessageContent(bodyText: "Payment activity appeared on 2026-05-03."),
            now: receivedAt
        )

        var queue = ProposedRecordReviewQueue()
        let firstItem = try queue.enqueue(proposal)
        let duplicateItem = try queue.enqueue(proposal)

        XCTAssertTrue(firstItem.attentionFlags.contains(.lowConfidence))
        XCTAssertTrue(firstItem.attentionFlags.contains(.missingAmount))
        XCTAssertTrue(duplicateItem.attentionFlags.contains(.duplicateCandidate))
        XCTAssertEqual(queue.items.map(\.proposal.reviewState), [.pending, .pending])
    }

    func testDeterministicParserExtractsPesoAmountAndCleansSenderDisplayName() throws {
        let receivedAt = try date("2026-05-10T00:00:00Z")
        let candidate = FinanceEmailCandidate(
            source: try source(messageID: "foodpanda", internalDate: receivedAt),
            sender: "foodpanda <contact@foodpanda.ph>",
            subject: "Your foodpanda receipt",
            receivedAt: receivedAt,
            snippet: "Order total ₱249.00"
        )

        let proposal = try DeterministicEmailParser.parse(
            candidate: candidate,
            content: try EmailMessageContent(bodyText: "Order total: ₱249.00\nDate: 2026-05-10"),
            now: receivedAt
        )

        XCTAssertEqual(proposal.amount?.amount, Decimal(249))
        XCTAssertEqual(proposal.amount?.currencyCode, "PHP")
        XCTAssertEqual(proposal.merchantOrPayee, "foodpanda")
    }

    func testReceiptParsingUsesTotalAmountInsteadOfItemPrices() throws {
        let receivedAt = try date("2026-05-10T00:00:00Z")
        let candidate = FinanceEmailCandidate(
            source: try source(messageID: "multi-item-receipt", internalDate: receivedAt),
            sender: "foodpanda <contact@foodpanda.ph>",
            subject: "Your foodpanda bill and receipt",
            receivedAt: receivedAt,
            snippet: "Multiple items in your order"
        )

        let proposal = try DeterministicEmailParser.parse(
            candidate: candidate,
            content: try EmailMessageContent(bodyText: """
            Burger PHP 149.00
            Fries PHP 79.00
            Delivery fee PHP 49.00
            Order total PHP 277.00
            Date: 2026-05-10
            """),
            now: receivedAt
        )

        XCTAssertEqual(proposal.kind, .expense)
        XCTAssertEqual(proposal.amount?.amount, Decimal(277))
        XCTAssertEqual(proposal.merchantOrPayee, "foodpanda")
    }

    func testCommonPurchaseEmailsUseFinalTotalAndCleanMerchantNames() throws {
        let receivedAt = try date("2026-05-10T00:00:00Z")
        let cases = [
            CommonPurchaseEmailCase(
                name: "pandamart-multi-item",
                sender: "pandamart <contact@pandamart.ph>",
                subject: "Your pandamart order receipt",
                snippet: "Your order has been delivered",
                body: """
                Fresh Milk PHP 95.00
                Eggs PHP 165.00
                Delivery fee PHP 49.00
                Service fee PHP 12.00
                Grand total PHP 321.00
                Date: 2026-05-09
                """,
                expectedPayee: "pandamart",
                expectedAmount: Decimal(321)
            ),
            CommonPurchaseEmailCase(
                name: "grab-receipt",
                sender: "Grab <no-reply@grab.com>",
                subject: "Your Grab receipt",
                snippet: "Amount paid PHP 182.75",
                body: """
                GrabCar fare PHP 160.00
                Platform fee PHP 12.75
                Amount paid PHP 182.75
                Purchase date: 2026-05-08
                """,
                expectedPayee: "Grab",
                expectedAmount: Decimal(string: "182.75")!
            ),
            CommonPurchaseEmailCase(
                name: "marketplace-order",
                sender: "Shopee <noreply@shopee.ph>",
                subject: "Your Shopee order is confirmed",
                snippet: "Order total: ₱1,299.00",
                body: """
                Wireless mouse ₱799.00
                Keyboard mat ₱350.00
                Shipping ₱150.00
                Order total: ₱1,299.00
                Date: 2026-05-07
                """,
                expectedPayee: "Shopee",
                expectedAmount: Decimal(1299)
            )
        ]

        for testCase in cases {
            let candidate = FinanceEmailCandidate(
                source: try source(messageID: testCase.name, internalDate: receivedAt),
                sender: testCase.sender,
                subject: testCase.subject,
                receivedAt: receivedAt,
                snippet: testCase.snippet
            )

            let proposal = try DeterministicEmailParser.parse(
                candidate: candidate,
                content: try EmailMessageContent(bodyText: testCase.body),
                now: receivedAt
            )

            XCTAssertEqual(proposal.kind, .expense, testCase.name)
            XCTAssertEqual(proposal.amount?.amount, testCase.expectedAmount, testCase.name)
            XCTAssertEqual(proposal.amount?.currencyCode, "PHP", testCase.name)
            XCTAssertEqual(proposal.merchantOrPayee, testCase.expectedPayee, testCase.name)
            XCTAssertFalse(proposal.confidence.reasons.contains("missing-amount"), testCase.name)
        }
    }

    func testConfirmingProposalCreatesTrustedRecordOnlyAfterReview() throws {
        let receivedAt = try date("2026-05-08T00:00:00Z")
        let category = try BudgetCategory(name: "Groceries", kind: .expense)
        let candidate = FinanceEmailCandidate(
            source: try source(messageID: "receipt", internalDate: receivedAt),
            sender: "orders@market.example",
            subject: "Receipt",
            receivedAt: receivedAt,
            snippet: "Total charged $84.25"
        )
        let proposal = try DeterministicEmailParser.parse(
            candidate: candidate,
            content: try EmailMessageContent(
                bodyText: "Merchant: Neighborhood Market\nTotal charged: $84.25\nPurchase date: 2026-05-04"
            ),
            now: receivedAt
        )

        var queue = ProposedRecordReviewQueue()
        _ = try queue.enqueue(proposal)

        let trusted = try queue.confirm(
            proposalID: proposal.id,
            input: ProposedRecordConfirmationInput(
                name: "Neighborhood Market",
                amount: try XCTUnwrap(proposal.amount),
                date: try XCTUnwrap(proposal.occurredAt),
                categoryID: category.id
            ),
            confirmedAt: receivedAt
        )

        XCTAssertEqual(queue.items.first?.proposal.reviewState, .confirmed(on: receivedAt))
        XCTAssertTrue(queue.confirmedSourceFingerprints.contains(proposal.source.stableMessageFingerprint))
        guard case let .expense(expense) = trusted else {
            return XCTFail("Expected confirmed expense")
        }
        XCTAssertEqual(expense.name, "Neighborhood Market")
        XCTAssertEqual(expense.categoryID, category.id)
    }

    func testCreditCardStatementProposalConfirmsAsPaymentOnlyVariableBill() throws {
        let receivedAt = try date("2026-05-08T00:00:00Z")
        let candidate = FinanceEmailCandidate(
            source: try source(messageID: "card-statement", internalDate: receivedAt),
            sender: "statements@card.example",
            subject: "Your credit card statement is ready",
            receivedAt: receivedAt,
            snippet: "Statement balance $843.22 due date 2026-05-25"
        )
        let proposal = try DeterministicEmailParser.parse(
            candidate: candidate,
            content: try EmailMessageContent(
                bodyText: "Biller: Card Example\nStatement balance: $843.22\nMinimum payment due on 2026-05-25"
            ),
            now: receivedAt
        )

        XCTAssertEqual(proposal.kind, .bill)
        XCTAssertEqual(proposal.billAmountType, .variableEstimate)
        XCTAssertEqual(proposal.billSpendingTreatment, .expensesTrackedSeparately)

        var queue = ProposedRecordReviewQueue()
        _ = try queue.enqueue(proposal)
        let trusted = try queue.confirm(
            proposalID: proposal.id,
            input: ProposedRecordConfirmationInput(
                name: try XCTUnwrap(proposal.merchantOrPayee),
                amount: try XCTUnwrap(proposal.amount),
                date: try XCTUnwrap(proposal.dueDate),
                paymentState: proposal.paymentState,
                billAmountType: proposal.billAmountType,
                billSpendingTreatment: proposal.billSpendingTreatment
            ),
            confirmedAt: receivedAt
        )

        guard case let .bill(bill) = trusted else {
            return XCTFail("Expected confirmed bill")
        }
        XCTAssertEqual(bill.amountType, .variableEstimate)
        XCTAssertEqual(bill.spendingTreatment, .expensesTrackedSeparately)
    }

    func testReviewQueueSupportsRejectDeferAndMerge() throws {
        let first = try proposal(messageID: "one")
        let second = try proposal(messageID: "two")
        let deferredUntil = try date("2026-05-09T00:00:00Z")
        let actionDate = try date("2026-05-08T00:00:00Z")

        var queue = ProposedRecordReviewQueue()
        _ = try queue.enqueue(first)
        _ = try queue.enqueue(second)

        try queue.reject(proposalID: first.id, rejectedAt: actionDate)
        try queue.deferProposal(proposalID: second.id, until: deferredUntil)

        XCTAssertEqual(queue.items[0].proposal.reviewState, .rejected(on: actionDate))
        XCTAssertEqual(queue.items[1].proposal.reviewState, .deferred(until: deferredUntil))

        let third = try proposal(messageID: "three")
        _ = try queue.enqueue(third)
        try queue.merge(proposalID: third.id, into: second.id, mergedAt: actionDate)

        XCTAssertEqual(queue.items[2].proposal.reviewState, .merged(into: second.id, on: actionDate))
    }

    func testPrivacySummaryDoesNotRetainRawBodyText() throws {
        let content = try EmailMessageContent(bodyText: "Raw card details and balances should remain transient.")
        let candidate = FinanceEmailCandidate(
            source: try source(messageID: "privacy"),
            sender: "alerts@bank.example",
            subject: "Private subject",
            receivedAt: Date(),
            snippet: "Private snippet",
            discoveryReasons: ["privacy-test"]
        )

        let summary = EmailIngestionPrivacy.redactedDebugSummary(for: candidate)

        XCTAssertFalse(summary.contains(content.bodyText))
        XCTAssertFalse(summary.contains(candidate.subject))
        XCTAssertFalse(summary.contains("Private snippet"))
    }

    private func proposal(messageID: String) throws -> ProposedFinancialRecord {
        let receivedAt = try date("2026-05-08T00:00:00Z")
        return try DeterministicEmailParser.parse(
            candidate: FinanceEmailCandidate(
                source: try source(messageID: messageID, internalDate: receivedAt),
                sender: "orders@market.example",
                subject: "Receipt",
                receivedAt: receivedAt,
                snippet: "Total charged $12.00"
            ),
            content: try EmailMessageContent(bodyText: "Merchant: Market\nTotal charged: $12.00\nPurchase date: 2026-05-04"),
            now: receivedAt
        )
    }

    private func loadFixtures() throws -> [MessyEmailFixture] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "messy-email-fixtures", withExtension: "json"))
        return try JSONDecoder().decode([MessyEmailFixture].self, from: Data(contentsOf: url))
    }

    private func source(messageID: String, internalDate: Date = Date()) throws -> EmailMessageSourceReference {
        try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: messageID,
            internalDate: internalDate,
            senderDomain: "example"
        )
    }

    private func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }

    private func isoString(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private func decimal(_ string: String) -> Decimal? {
        Decimal(string: string)
    }
}

private struct MessyEmailFixture: Decodable {
    var name: String
    var sender: String
    var subject: String
    var snippet: String?
    var body: String
    var expectedKind: String
    var expectedAmount: String?
    var expectedPayee: String
    var expectedDate: String
}

private struct CommonPurchaseEmailCase {
    var name: String
    var sender: String
    var subject: String
    var snippet: String
    var body: String
    var expectedPayee: String
    var expectedAmount: Decimal
}
