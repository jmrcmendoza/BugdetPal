import Foundation

public enum PostLaunchMonitoringMetric: String, Codable, Equatable, Sendable {
    case crashFreeSessions
    case supportVolume
    case onboardingCompletion
    case firstRecordCreated
    case dataDeletionRequests
    case safeToSpendDefects
    case appStoreReviewThemes
    case gmailFailures
}

public enum PostLaunchEscalationReason: String, Codable, Equatable, Sendable {
    case dataLoss
    case sensitiveDataLeak
    case launchCrashSpike
    case incorrectSafeToSpend
    case appStorePrivacyMismatch
}

public struct PostLaunchMonitoringPlan: Codable, Equatable, Sendable {
    public var metrics: [PostLaunchMonitoringMetric]
    public var escalationReasons: [PostLaunchEscalationReason]

    public init(
        metrics: [PostLaunchMonitoringMetric] = Self.defaultMetrics,
        escalationReasons: [PostLaunchEscalationReason] = Self.defaultEscalationReasons
    ) {
        self.metrics = metrics
        self.escalationReasons = escalationReasons
    }

    public static let defaultMetrics: [PostLaunchMonitoringMetric] = [
        .crashFreeSessions,
        .supportVolume,
        .onboardingCompletion,
        .firstRecordCreated,
        .dataDeletionRequests,
        .safeToSpendDefects,
        .appStoreReviewThemes
    ]

    public static let defaultEscalationReasons: [PostLaunchEscalationReason] = [
        .dataLoss,
        .sensitiveDataLeak,
        .launchCrashSpike,
        .incorrectSafeToSpend,
        .appStorePrivacyMismatch
    ]
}
