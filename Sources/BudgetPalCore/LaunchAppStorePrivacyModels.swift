import Foundation

public enum AppStorePrivacyDataCategory: String, Codable, Equatable, Sendable {
    case financialInfo
    case userContentEmails
    case contactInfo
    case identifiers
    case usageData
    case diagnostics
}

public enum AppStorePrivacyUse: String, Codable, Equatable, Sendable {
    case appFunctionality
    case analytics
    case diagnostics
    case customerSupport
}

public struct AppStorePrivacyDisclosure: Codable, Equatable, Sendable {
    public var category: AppStorePrivacyDataCategory
    public var isCollected: Bool
    public var isLinkedToUser: Bool
    public var isUsedForTracking: Bool
    public var uses: [AppStorePrivacyUse]

    public init(
        category: AppStorePrivacyDataCategory,
        isCollected: Bool,
        isLinkedToUser: Bool,
        isUsedForTracking: Bool = false,
        uses: [AppStorePrivacyUse]
    ) {
        self.category = category
        self.isCollected = isCollected
        self.isLinkedToUser = isLinkedToUser
        self.isUsedForTracking = isUsedForTracking
        self.uses = uses
    }
}

public struct LaunchFeatureSet: Codable, Equatable, Sendable {
    public var manualBudgetingEnabled: Bool
    public var gmailEnabled: Bool
    public var analyticsEnabled: Bool
    public var crashReportingEnabled: Bool
    public var supportEnabled: Bool

    public init(
        manualBudgetingEnabled: Bool = true,
        gmailEnabled: Bool = false,
        analyticsEnabled: Bool = false,
        crashReportingEnabled: Bool = false,
        supportEnabled: Bool = false
    ) {
        self.manualBudgetingEnabled = manualBudgetingEnabled
        self.gmailEnabled = gmailEnabled
        self.analyticsEnabled = analyticsEnabled
        self.crashReportingEnabled = crashReportingEnabled
        self.supportEnabled = supportEnabled
    }
}

public enum AppStorePrivacyDisclosureBuilder {
    public static func disclosures(for features: LaunchFeatureSet) -> [AppStorePrivacyDisclosure] {
        [
            AppStorePrivacyDisclosure(
                category: .financialInfo,
                isCollected: features.manualBudgetingEnabled,
                isLinkedToUser: false,
                uses: [.appFunctionality]
            ),
            AppStorePrivacyDisclosure(
                category: .userContentEmails,
                isCollected: features.gmailEnabled,
                isLinkedToUser: features.gmailEnabled,
                uses: features.gmailEnabled ? [.appFunctionality] : []
            ),
            AppStorePrivacyDisclosure(
                category: .contactInfo,
                isCollected: features.supportEnabled || features.gmailEnabled,
                isLinkedToUser: features.supportEnabled || features.gmailEnabled,
                uses: features.supportEnabled ? [.customerSupport] : []
            ),
            AppStorePrivacyDisclosure(
                category: .identifiers,
                isCollected: features.analyticsEnabled || features.crashReportingEnabled,
                isLinkedToUser: features.analyticsEnabled || features.crashReportingEnabled,
                uses: features.analyticsEnabled ? [.analytics] : []
            ),
            AppStorePrivacyDisclosure(
                category: .usageData,
                isCollected: features.analyticsEnabled,
                isLinkedToUser: features.analyticsEnabled,
                uses: features.analyticsEnabled ? [.analytics] : []
            ),
            AppStorePrivacyDisclosure(
                category: .diagnostics,
                isCollected: features.crashReportingEnabled,
                isLinkedToUser: features.crashReportingEnabled,
                uses: features.crashReportingEnabled ? [.diagnostics] : []
            )
        ]
    }
}
