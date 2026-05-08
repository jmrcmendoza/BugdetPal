import XCTest
@testable import BudgetPalCore

final class LaunchAnalyticsModelsTests: XCTestCase {
    func testAdapterTracksPrivacySafeAnalyticsSignal() throws {
        let client = RecordingAnalyticsClient()
        let adapter = LaunchSignalAnalyticsAdapter(client: client)
        let signal = try LaunchSignal(
            kind: .analyticsEvent,
            name: .onboardingCompleted,
            fields: [
                .workflow: .label(try LaunchPrivacySafeLabel("manual_budgeting")),
                .screen: .label(try LaunchPrivacySafeLabel("onboarding")),
                .status: .label(try LaunchPrivacySafeLabel("completed")),
                .enabled: .flag(true),
                .durationBucket: .durationBucket(.threeToTenSeconds)
            ]
        )

        try adapter.track(signal)

        XCTAssertEqual(client.events, [
            AnalyticsEvent(
                name: "onboardingCompleted",
                properties: [
                    "workflow": "manual_budgeting",
                    "screen": "onboarding",
                    "status": "completed",
                    "enabled": "true",
                    "durationBucket": "threeToTenSeconds"
                ]
            )
        ])
    }

    func testAdapterRejectsCrashSignal() throws {
        let client = RecordingAnalyticsClient()
        let adapter = LaunchSignalAnalyticsAdapter(client: client)
        let signal = try LaunchSignal(
            kind: .crashBreadcrumb,
            name: .appErrorShown,
            fields: [.screen: .label(try LaunchPrivacySafeLabel("dashboard"))]
        )

        XCTAssertThrowsError(try adapter.track(signal)) { error in
            XCTAssertEqual(error as? LaunchAnalyticsError, .unsupportedSignalKind(.crashBreadcrumb))
        }
        XCTAssertTrue(client.events.isEmpty)
    }

    func testAdapterDoesNotExposeRawAnalyticsDictionaryAPI() throws {
        let client = RecordingAnalyticsClient()
        let adapter = LaunchSignalAnalyticsAdapter(client: client)
        let signal = try LaunchSignal(
            kind: .analyticsEvent,
            name: .recordCreated,
            fields: [
                .recordType: .label(try LaunchPrivacySafeLabel("expense")),
                .countBucket: .countBucket(.one)
            ]
        )

        try adapter.track(signal)

        XCTAssertEqual(client.events.first?.properties["recordType"], "expense")
        XCTAssertNil(client.events.first?.properties["amount"])
        XCTAssertNil(client.events.first?.properties["merchant"])
        XCTAssertNil(client.events.first?.properties["emailBody"])
    }
}

private final class RecordingAnalyticsClient: AnalyticsClient {
    private(set) var events: [AnalyticsEvent] = []

    func track(_ event: AnalyticsEvent) {
        events.append(event)
    }
}
