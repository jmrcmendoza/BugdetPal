import XCTest
@testable import BudgetPalCore

final class LaunchCrashReportingModelsTests: XCTestCase {
    func testRecordsPrivacySafeCrashBreadcrumb() throws {
        let client = RecordingCrashReportingClient()
        let adapter = LaunchSignalCrashReportingAdapter(client: client)
        let signal = try LaunchSignal(
            kind: .crashBreadcrumb,
            name: .appErrorShown,
            fields: [
                .screen: .label(try LaunchPrivacySafeLabel("dashboard")),
                .errorClass: .label(try LaunchPrivacySafeLabel("validation_error"))
            ]
        )

        try adapter.record(signal)

        XCTAssertEqual(client.breadcrumbs, [
            CrashBreadcrumb(
                name: "appErrorShown",
                metadata: [
                    "screen": "dashboard",
                    "errorClass": "validation_error"
                ]
            )
        ])
    }

    func testRejectsAnalyticsSignalForCrashBreadcrumb() throws {
        let client = RecordingCrashReportingClient()
        let adapter = LaunchSignalCrashReportingAdapter(client: client)
        let signal = try LaunchSignal(kind: .analyticsEvent, name: .supportOpened)

        XCTAssertThrowsError(try adapter.record(signal)) { error in
            XCTAssertEqual(error as? LaunchCrashReportingError, .unsupportedSignalKind(.analyticsEvent))
        }
        XCTAssertTrue(client.breadcrumbs.isEmpty)
    }

    func testSetsPrivacySafeCrashCustomKey() throws {
        let client = RecordingCrashReportingClient()
        let adapter = LaunchSignalCrashReportingAdapter(client: client)
        let signal = try LaunchSignal(
            kind: .crashCustomKey,
            name: .appErrorShown,
            fields: [.screen: .label(try LaunchPrivacySafeLabel("bill_form"))]
        )

        try adapter.setCustomKey(signal, field: .screen)

        XCTAssertEqual(client.customKeys, [CrashCustomKey(name: "screen", value: "bill_form")])
    }
}

private final class RecordingCrashReportingClient: CrashReportingClient {
    private(set) var breadcrumbs: [CrashBreadcrumb] = []
    private(set) var customKeys: [CrashCustomKey] = []

    func recordBreadcrumb(_ breadcrumb: CrashBreadcrumb) {
        breadcrumbs.append(breadcrumb)
    }

    func setCustomKey(_ key: CrashCustomKey) {
        customKeys.append(key)
    }
}
