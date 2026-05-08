import XCTest
@testable import BudgetPalCore

final class LaunchPrivacyModelsTests: XCTestCase {
    func testBuildsAllowlistedLaunchSignalWithoutSensitivePayloads() throws {
        let signal = try LaunchSignal(
            kind: .analyticsEvent,
            name: .recordCreated,
            fields: [
                .workflow: .label(try LaunchPrivacySafeLabel("manual_budgeting")),
                .screen: .label(try LaunchPrivacySafeLabel("bill_form")),
                .recordType: .label(try LaunchPrivacySafeLabel("bill")),
                .status: .label(try LaunchPrivacySafeLabel("completed")),
                .enabled: .flag(true),
                .countBucket: .countBucket(.one),
                .durationBucket: .durationBucket(.oneToThreeSeconds)
            ]
        )

        XCTAssertEqual(signal.kind, .analyticsEvent)
        XCTAssertEqual(signal.name, .recordCreated)
        XCTAssertTrue(LaunchPrivacyReview.accepts(signal))
    }

    func testRejectsSensitiveLaunchLabels() {
        let sensitiveValues = [
            "amount_42_35",
            "balance_1000",
            "merchant_acme",
            "payee_landlord",
            "email_subject_invoice",
            "raw_email_body",
            "oauth_token",
            "access_token",
            "parser_payload",
            "ai_prompt",
            "support_message",
            "user@example.com",
            "account_123456"
        ]

        for value in sensitiveValues {
            XCTAssertThrowsError(try LaunchPrivacySafeLabel(value), value) { error in
                XCTAssertEqual(error as? LaunchPrivacyValidationError, .sensitiveLabel(value))
            }
        }
    }

    func testRejectsFreeformOrUnexpectedLabelShapes() {
        let unsafeValues = [
            "",
            "Bill Form",
            "bill-form",
            "paid!",
            "this_label_is_far_too_long_for_budgetpal_launch_diagnostics_and_should_be_rejected"
        ]

        for value in unsafeValues {
            XCTAssertThrowsError(try LaunchPrivacySafeLabel(value), value) { error in
                XCTAssertEqual(error as? LaunchPrivacyValidationError, .sensitiveLabel(value))
            }
        }
    }

    func testRejectsMismatchedFieldValueTypes() throws {
        XCTAssertThrowsError(
            try LaunchSignal(
                kind: .crashCustomKey,
                name: .appErrorShown,
                fields: [.screen: .flag(true)]
            )
        ) { error in
            XCTAssertEqual(error as? LaunchPrivacyValidationError, .disallowedField("screen"))
        }

        XCTAssertThrowsError(
            try LaunchSignal(
                kind: .analyticsEvent,
                name: .safeToSpendViewed,
                fields: [.enabled: .label(try LaunchPrivacySafeLabel("true"))]
            )
        ) { error in
            XCTAssertEqual(error as? LaunchPrivacyValidationError, .disallowedField("enabled"))
        }
    }

    func testDocumentsDisallowedLaunchPayloadClasses() {
        XCTAssertTrue(LaunchPrivacyReview.disallowedPayloadExamples.contains("raw financial amounts"))
        XCTAssertTrue(LaunchPrivacyReview.disallowedPayloadExamples.contains("raw email sender, subject, snippet, or body"))
        XCTAssertTrue(LaunchPrivacyReview.disallowedPayloadExamples.contains("OAuth tokens"))
        XCTAssertTrue(LaunchPrivacyReview.disallowedPayloadExamples.contains("parser payloads or evidence"))
    }
}
