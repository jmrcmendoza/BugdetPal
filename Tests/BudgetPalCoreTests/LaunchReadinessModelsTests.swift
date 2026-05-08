import XCTest
@testable import BudgetPalCore

final class LaunchReadinessModelsTests: XCTestCase {
    func testUsesIPhone12ProAsPrimaryLaunchQADevice() {
        let device = LaunchDeviceProfile.iPhone12Pro

        XCTAssertEqual(device.modelName, "iPhone 12 Pro")
        XCTAssertEqual(device.priority, .primary)
    }

    func testExternalBetaGateRequiresPrimaryDeviceCoverage() {
        let gate = LaunchReadinessGate(
            checks: [
                LaunchReadinessCheck(
                    id: "manual-budgeting-smoke",
                    kind: .betaWorkflow,
                    title: "Manual budgeting smoke test",
                    isComplete: true,
                    coveredDevices: []
                )
            ]
        )

        XCTAssertThrowsError(try gate.validateForExternalBeta()) { error in
            XCTAssertEqual(error as? LaunchReadinessValidationError, .missingPrimaryDevice)
        }
    }

    func testExternalBetaGateRequiresAllRequiredChecksComplete() {
        let gate = LaunchReadinessGate(
            checks: [
                LaunchReadinessCheck(
                    id: "accessibility-smoke",
                    kind: .accessibility,
                    title: "Accessibility smoke test",
                    isComplete: false,
                    coveredDevices: [.iPhone12Pro]
                )
            ]
        )

        XCTAssertThrowsError(try gate.validateForExternalBeta()) { error in
            XCTAssertEqual(error as? LaunchReadinessValidationError, .incompleteRequiredCheck("accessibility-smoke"))
        }
    }

    func testExternalBetaGatePassesWhenRequiredChecksCoverIPhone12Pro() throws {
        let gate = LaunchReadinessGate(
            checks: [
                LaunchReadinessCheck(
                    id: "manual-budgeting-smoke",
                    kind: .betaWorkflow,
                    title: "Manual budgeting smoke test",
                    isComplete: true,
                    coveredDevices: [.iPhone12Pro]
                ),
                LaunchReadinessCheck(
                    id: "privacy-smoke",
                    kind: .privacy,
                    title: "Privacy smoke test",
                    isComplete: true,
                    coveredDevices: [.iPhone12Pro]
                )
            ]
        )

        XCTAssertNoThrow(try gate.validateForExternalBeta())
    }
}
