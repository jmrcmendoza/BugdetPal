import XCTest
@testable import BudgetPalCore

final class LaunchSupportModelsTests: XCTestCase {
    func testBuildsSupportEnvelopeWithSafeDiagnosticsAndPrivacyReminder() throws {
        let snapshot = SupportDiagnosticSnapshot(
            appVersion: try LaunchPrivacySafeLabel("v1_0"),
            buildNumber: try LaunchPrivacySafeLabel("build_1"),
            osFamily: try LaunchPrivacySafeLabel("ios"),
            localeIdentifier: try LaunchPrivacySafeLabel("en_us"),
            enabledFeatures: [try LaunchPrivacySafeLabel("manual_budgeting")]
        )
        let envelope = SupportRequestEnvelope(
            topic: .safeToSpend,
            diagnosticSnapshot: snapshot,
            includeDiagnostics: true
        )

        XCTAssertEqual(envelope.diagnosticSnapshot.device, .iPhone12Pro)
        XCTAssertTrue(envelope.privacyReminder.contains("balances"))
        XCTAssertTrue(envelope.privacyReminder.contains("raw email text"))
        XCTAssertTrue(envelope.privacyReminder.contains("tokens"))
    }

    func testSupportDiagnosticsRejectUnsafeValues() {
        XCTAssertThrowsError(
            try SupportDiagnosticSnapshot(
                appVersion: LaunchPrivacySafeLabel("v1_0"),
                buildNumber: LaunchPrivacySafeLabel("build_1"),
                osFamily: LaunchPrivacySafeLabel("ios"),
                localeIdentifier: LaunchPrivacySafeLabel("user@example.com")
            )
        )
    }

    func testDefinesDeletionAndDisconnectGuidance() {
        XCTAssertEqual(SupportDeletionGuidance.profileAccount.rawValue, "Delete your BudgetPal profile to remove synced profile records and the account identity.")
        XCTAssertEqual(SupportDeletionGuidance.gmailDisconnect.rawValue, "Disconnect Gmail to stop future scans and remove stored token state.")
        XCTAssertEqual(SupportDeletionGuidance.confirmedRecords.rawValue, "Confirmed records created from reviewed proposals remain until you delete them.")
    }
}
