import XCTest
@testable import BudgetPalCore

final class UserPreferencesModelsTests: XCTestCase {
    func testDefaultPreferencesUsePHPAndOnlySupportPHPAndUSD() throws {
        XCTAssertEqual(BudgetPreferences.default.currencyCode, "PHP")
        XCTAssertEqual(SupportedCurrency.allCases.map(\.rawValue), ["PHP", "USD"])
    }

    func testPreferencesOnboardingReminderAndOverrideRoundTrip() throws {
        let billID = UUID()
        let preferences = try BudgetPreferences(
            cadence: .payCycle(days: 14),
            currencyCode: "php",
            remindersEnabled: true,
            aiParsingEnabled: true,
            cloudSyncEnabled: true
        )
        let onboarding = OnboardingState(
            completedAt: Date(),
            acceptedLocalFirstPrivacy: true,
            notificationPermissionPrompted: true
        )
        let reminder = try ReminderPreference(billID: billID, daysBeforeDue: 2, hour: 8, minute: 30)
        let override = BillPaymentOverride(
            billID: billID,
            occurrenceDate: try date("2026-05-08T00:00:00Z"),
            paymentState: .paid(on: try date("2026-05-08T00:00:00Z"))
        )

        let encoded = try JSONEncoder().encode([Payload(
            preferences: preferences,
            onboarding: onboarding,
            reminder: reminder,
            override: override
        )])
        let decoded = try JSONDecoder().decode([Payload].self, from: encoded)

        XCTAssertEqual(decoded.first?.preferences.currencyCode, "PHP")
        XCTAssertEqual(decoded.first?.onboarding.isComplete, true)
        XCTAssertEqual(decoded.first?.reminder.daysBeforeDue, 2)
        XCTAssertEqual(decoded.first?.override.id, BillPaymentOverride.key(
            billID: billID,
            occurrenceDate: try date("2026-05-08T00:00:00Z")
        ))
    }

    func testIntegrationContractsValidateAIResponseToProposalBoundary() throws {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account",
            messageID: "message",
            internalDate: Date(),
            senderDomain: "example.com"
        )
        let response = AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 42),
            occurredAt: Date(),
            merchantOrPayee: "Market",
            categoryHint: "Groceries",
            confidence: try ParserConfidence(score: 0.82, reasons: ["ai_schema", "amount"])
        )

        let proposal = try response.proposedRecord(source: source)

        XCTAssertEqual(proposal.parserIdentifier, "openai-assisted-email-parser-v1")
        XCTAssertFalse(proposal.isTrustedFinancialState)
        XCTAssertEqual(ProposedRecordReviewQueue.attentionFlags(for: proposal), [])
        XCTAssertEqual(OpenAIEmailParsingConfiguration().defaultModel, "gpt-5.4-mini")
    }

    func testRejectsInvalidPreferenceValues() {
        XCTAssertThrowsError(try BudgetPreferences(cadence: .payCycle(days: 0)))
        XCTAssertThrowsError(try BudgetPreferences(currencyCode: ""))
        XCTAssertThrowsError(try BudgetPreferences(currencyCode: "EUR"))
        XCTAssertThrowsError(try ReminderPreference(billID: UUID(), daysBeforeDue: -1))
        XCTAssertThrowsError(try ReminderPreference(billID: UUID(), hour: 24))
    }

    private struct Payload: Codable, Equatable {
        var preferences: BudgetPreferences
        var onboarding: OnboardingState
        var reminder: ReminderPreference
        var override: BillPaymentOverride
    }

    private func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }
}
