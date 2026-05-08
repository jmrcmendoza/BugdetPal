import XCTest
@testable import BudgetPalCore

final class LaunchMonitoringModelsTests: XCTestCase {
    func testDefaultMonitoringPlanCoversLaunchSignalsAndEscalations() {
        let plan = PostLaunchMonitoringPlan()

        XCTAssertTrue(plan.metrics.contains(.crashFreeSessions))
        XCTAssertTrue(plan.metrics.contains(.supportVolume))
        XCTAssertTrue(plan.metrics.contains(.onboardingCompletion))
        XCTAssertTrue(plan.metrics.contains(.dataDeletionRequests))
        XCTAssertTrue(plan.metrics.contains(.safeToSpendDefects))
        XCTAssertFalse(plan.metrics.contains(.gmailFailures))

        XCTAssertTrue(plan.escalationReasons.contains(.dataLoss))
        XCTAssertTrue(plan.escalationReasons.contains(.sensitiveDataLeak))
        XCTAssertTrue(plan.escalationReasons.contains(.incorrectSafeToSpend))
        XCTAssertTrue(plan.escalationReasons.contains(.appStorePrivacyMismatch))
    }

    func testCanIncludeGmailMonitoringOnlyWhenFeatureIsLaunchApproved() {
        let plan = PostLaunchMonitoringPlan(metrics: PostLaunchMonitoringPlan.defaultMetrics + [.gmailFailures])

        XCTAssertTrue(plan.metrics.contains(.gmailFailures))
    }
}
