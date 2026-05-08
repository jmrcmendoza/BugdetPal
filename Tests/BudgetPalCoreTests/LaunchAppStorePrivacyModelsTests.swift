import XCTest
@testable import BudgetPalCore

final class LaunchAppStorePrivacyModelsTests: XCTestCase {
    func testManualOnlyDisclosureDoesNotCollectEmailUsageOrDiagnostics() {
        let disclosures = AppStorePrivacyDisclosureBuilder.disclosures(for: LaunchFeatureSet())

        XCTAssertEqual(disclosures.disclosure(.financialInfo)?.isCollected, true)
        XCTAssertEqual(disclosures.disclosure(.financialInfo)?.isUsedForTracking, false)
        XCTAssertEqual(disclosures.disclosure(.userContentEmails)?.isCollected, false)
        XCTAssertEqual(disclosures.disclosure(.usageData)?.isCollected, false)
        XCTAssertEqual(disclosures.disclosure(.diagnostics)?.isCollected, false)
    }

    func testEnabledServicesChangePrivacyDisclosureMapping() {
        let disclosures = AppStorePrivacyDisclosureBuilder.disclosures(for: LaunchFeatureSet(
            gmailEnabled: true,
            analyticsEnabled: true,
            crashReportingEnabled: true,
            supportEnabled: true
        ))

        XCTAssertEqual(disclosures.disclosure(.userContentEmails)?.isCollected, true)
        XCTAssertEqual(disclosures.disclosure(.contactInfo)?.uses, [.customerSupport])
        XCTAssertEqual(disclosures.disclosure(.usageData)?.uses, [.analytics])
        XCTAssertEqual(disclosures.disclosure(.diagnostics)?.uses, [.diagnostics])
        XCTAssertTrue(disclosures.allSatisfy { !$0.isUsedForTracking })
    }
}

private extension Array where Element == AppStorePrivacyDisclosure {
    func disclosure(_ category: AppStorePrivacyDataCategory) -> AppStorePrivacyDisclosure? {
        first { $0.category == category }
    }
}
