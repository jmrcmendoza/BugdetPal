import XCTest
@testable import BudgetPalCore

final class LaunchTestFlightModelsTests: XCTestCase {
    func testValidatesTestFlightCandidateWithPassingIPhone12ProGate() throws {
        let candidate = try TestFlightBuildCandidate(
            version: "1.0",
            buildNumber: "1",
            releaseNotes: try LaunchPrivacySafeLabel("manual_beta"),
            readinessGate: LaunchReadinessGate(checks: [
                LaunchReadinessCheck(
                    id: "manual-budgeting-smoke",
                    kind: .betaWorkflow,
                    title: "Manual budgeting smoke",
                    isComplete: true,
                    coveredDevices: [.iPhone12Pro]
                )
            ])
        )

        XCTAssertNoThrow(try candidate.validateForInternalTesting())
    }

    func testRejectsEmptyVersionOrBuildNumber() throws {
        XCTAssertThrowsError(
            try TestFlightBuildCandidate(
                version: "",
                buildNumber: "1",
                releaseNotes: LaunchPrivacySafeLabel("manual_beta"),
                readinessGate: LaunchReadinessGate(checks: [])
            )
        ) { error in
            XCTAssertEqual(error as? TestFlightReadinessError, .emptyVersion)
        }

        XCTAssertThrowsError(
            try TestFlightBuildCandidate(
                version: "1.0",
                buildNumber: " ",
                releaseNotes: LaunchPrivacySafeLabel("manual_beta"),
                readinessGate: LaunchReadinessGate(checks: [])
            )
        ) { error in
            XCTAssertEqual(error as? TestFlightReadinessError, .emptyBuildNumber)
        }
    }

    func testFailsCandidateWhenBetaGateFails() throws {
        let candidate = try TestFlightBuildCandidate(
            version: "1.0",
            buildNumber: "1",
            releaseNotes: try LaunchPrivacySafeLabel("manual_beta"),
            readinessGate: LaunchReadinessGate(checks: [
                LaunchReadinessCheck(
                    id: "privacy-smoke",
                    kind: .privacy,
                    title: "Privacy smoke",
                    isComplete: false,
                    coveredDevices: [.iPhone12Pro]
                )
            ])
        )

        XCTAssertThrowsError(try candidate.validateForInternalTesting()) { error in
            XCTAssertEqual(error as? TestFlightReadinessError, .betaGateFailed)
        }
    }
}
