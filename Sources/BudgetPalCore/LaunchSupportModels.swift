import Foundation

public enum SupportDiagnosticError: Error, Equatable {
    case unsafeDiagnosticValue(String)
}

public enum SupportTopic: String, Codable, Equatable, Sendable {
    case budgeting
    case safeToSpend
    case reminders
    case dataDeletion
    case gmailDisconnect
    case appCrash
    case accessibility
    case other
}

public struct SupportDiagnosticSnapshot: Codable, Equatable, Sendable {
    public var appVersion: LaunchPrivacySafeLabel
    public var buildNumber: LaunchPrivacySafeLabel
    public var device: LaunchDeviceProfile
    public var osFamily: LaunchPrivacySafeLabel
    public var localeIdentifier: LaunchPrivacySafeLabel
    public var enabledFeatures: [LaunchPrivacySafeLabel]

    public init(
        appVersion: LaunchPrivacySafeLabel,
        buildNumber: LaunchPrivacySafeLabel,
        device: LaunchDeviceProfile = .iPhone12Pro,
        osFamily: LaunchPrivacySafeLabel,
        localeIdentifier: LaunchPrivacySafeLabel,
        enabledFeatures: [LaunchPrivacySafeLabel] = []
    ) {
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.device = device
        self.osFamily = osFamily
        self.localeIdentifier = localeIdentifier
        self.enabledFeatures = enabledFeatures
    }
}

public struct SupportRequestEnvelope: Codable, Equatable, Sendable {
    public var topic: SupportTopic
    public var diagnosticSnapshot: SupportDiagnosticSnapshot
    public var includeDiagnostics: Bool

    public init(
        topic: SupportTopic,
        diagnosticSnapshot: SupportDiagnosticSnapshot,
        includeDiagnostics: Bool
    ) {
        self.topic = topic
        self.diagnosticSnapshot = diagnosticSnapshot
        self.includeDiagnostics = includeDiagnostics
    }

    public var privacyReminder: String {
        "Do not include balances, bill names, merchant names, account numbers, raw email text, tokens, or screenshots with sensitive financial details."
    }
}

public enum SupportDeletionGuidance: String, Codable, Equatable, Sendable {
    case localData = "Delete local records from BudgetPal before uninstalling."
    case profileAccount = "Delete your BudgetPal profile to remove synced profile records and the account identity."
    case gmailDisconnect = "Disconnect Gmail to stop future scans and remove stored token state."
    case confirmedRecords = "Confirmed records created from reviewed proposals remain until you delete them."
}
