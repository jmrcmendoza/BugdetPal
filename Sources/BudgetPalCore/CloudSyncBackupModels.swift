import Foundation

public enum CloudSyncValidationError: Error, Equatable {
    case emptyRecordIdentifier
    case emptyDeviceIdentifier
    case emptyExportRequestIdentifier
    case invalidDeletionScope
}

public enum CloudSyncBackendDecision: String, Codable, Equatable, Sendable {
    case iCloudPrivateDatabase
    case customProfileBackend
    case customBackendDeferred
}

public enum SyncableRecordKind: String, CaseIterable, Codable, Equatable, Sendable {
    case income
    case incomeAmountOverride
    case bill
    case expense
    case category
    case budgetPeriod
    case paymentStateChange
    case reminderPreference
    case budgetPreferences
    case accountProfile
    case merchantWatchlist
    case proposedFinancialRecord
    case reviewQueueState
    case emailSourceReference
    case financeEmailCandidate
    case rawEmailContent
    case parserCandidate
    case aiAssistedProposal
    case rawAIPayload
    case gmailOAuthToken
    case safeToSpendSnapshot
    case analyticsEvent
    case crashBreadcrumb
    case supportDiagnostic
}

public enum SyncTrustLevel: String, Codable, Equatable, Sendable {
    case trusted
    case proposed
    case temporary
    case credential
    case derived
    case diagnostic
}

public enum CloudInclusion: String, Codable, Equatable, Sendable {
    case syncToICloud
    case syncToProfileBackend
    case localOnly
    case secureLocalOnly
    case deriveOnDevice
}

public enum BackupRetentionRule: String, Codable, Equatable, Sendable {
    case retainUntilUserDeletes
    case retainWhilePendingReview
    case discardAfterScan
    case keychainOnly
    case rebuildFromTrustedRecords
    case privacyReviewedAggregateOnly
}

public enum ConflictResolutionPolicy: String, Codable, Equatable, Sendable {
    case mergeTrustedFields
    case localOnly
    case keepCopiesForReview
    case rebuildFromTrustedRecords
}

public struct CloudSyncRecordPolicy: Codable, Equatable, Sendable {
    public var recordKind: SyncableRecordKind
    public var trustLevel: SyncTrustLevel
    public var cloudInclusion: CloudInclusion
    public var retentionRule: BackupRetentionRule
    public var conflictPolicy: ConflictResolutionPolicy
    public var exportableByUser: Bool
    public var deletedWithUserData: Bool

    public init(
        recordKind: SyncableRecordKind,
        trustLevel: SyncTrustLevel,
        cloudInclusion: CloudInclusion,
        retentionRule: BackupRetentionRule,
        conflictPolicy: ConflictResolutionPolicy,
        exportableByUser: Bool,
        deletedWithUserData: Bool
    ) {
        self.recordKind = recordKind
        self.trustLevel = trustLevel
        self.cloudInclusion = cloudInclusion
        self.retentionRule = retentionRule
        self.conflictPolicy = conflictPolicy
        self.exportableByUser = exportableByUser
        self.deletedWithUserData = deletedWithUserData
    }

    public var syncsToCloud: Bool {
        cloudInclusion == .syncToICloud || cloudInclusion == .syncToProfileBackend
    }
}

public struct CloudSyncPolicy: Codable, Equatable, Sendable {
    public var backendDecision: CloudSyncBackendDecision
    public var policies: [CloudSyncRecordPolicy]
    public var rawGmailContentSyncRequiresNewDecision: Bool
    public var safeToSpendUsesTrustedRecordsOnly: Bool

    public init(
        backendDecision: CloudSyncBackendDecision = .customProfileBackend,
        policies: [CloudSyncRecordPolicy] = Self.defaultPolicies,
        rawGmailContentSyncRequiresNewDecision: Bool = true,
        safeToSpendUsesTrustedRecordsOnly: Bool = true
    ) {
        self.backendDecision = backendDecision
        self.policies = policies
        self.rawGmailContentSyncRequiresNewDecision = rawGmailContentSyncRequiresNewDecision
        self.safeToSpendUsesTrustedRecordsOnly = safeToSpendUsesTrustedRecordsOnly
    }

    public func policy(for recordKind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        policies.first { $0.recordKind == recordKind } ?? Self.localOnlyPolicy(for: recordKind)
    }

    public var trustedCloudRecordKinds: [SyncableRecordKind] {
        SyncableRecordKind.allCases.filter { recordKind in
            let policy = policy(for: recordKind)
            return policy.trustLevel == .trusted && policy.syncsToCloud
        }
    }

    public static let defaultPolicies: [CloudSyncRecordPolicy] = [
        trustedSynced(.income),
        trustedSynced(.incomeAmountOverride),
        trustedSynced(.bill),
        trustedSynced(.expense),
        trustedSynced(.category),
        trustedSynced(.budgetPeriod),
        trustedSynced(.paymentStateChange),
        trustedSynced(.reminderPreference),
        trustedSynced(.budgetPreferences),
        profileSynced(.accountProfile),
        trustedSynced(.merchantWatchlist),
        proposedLocal(.proposedFinancialRecord),
        proposedLocal(.reviewQueueState),
        proposedLocal(.emailSourceReference),
        temporaryLocal(.financeEmailCandidate),
        temporaryLocal(.rawEmailContent),
        temporaryLocal(.parserCandidate),
        proposedLocal(.aiAssistedProposal),
        temporaryLocal(.rawAIPayload),
        secureLocal(.gmailOAuthToken),
        derivedLocal(.safeToSpendSnapshot),
        diagnosticLocal(.analyticsEvent),
        diagnosticLocal(.crashBreadcrumb),
        diagnosticLocal(.supportDiagnostic)
    ]

    private static func trustedSynced(_ kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .trusted,
            cloudInclusion: .syncToProfileBackend,
            retentionRule: .retainUntilUserDeletes,
            conflictPolicy: .mergeTrustedFields,
            exportableByUser: true,
            deletedWithUserData: true
        )
    }

    private static func profileSynced(_ kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .trusted,
            cloudInclusion: .syncToProfileBackend,
            retentionRule: .retainUntilUserDeletes,
            conflictPolicy: .mergeTrustedFields,
            exportableByUser: true,
            deletedWithUserData: true
        )
    }

    private static func proposedLocal(_ kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .proposed,
            cloudInclusion: .localOnly,
            retentionRule: .retainWhilePendingReview,
            conflictPolicy: .keepCopiesForReview,
            exportableByUser: true,
            deletedWithUserData: true
        )
    }

    private static func temporaryLocal(_ kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .temporary,
            cloudInclusion: .localOnly,
            retentionRule: .discardAfterScan,
            conflictPolicy: .localOnly,
            exportableByUser: false,
            deletedWithUserData: true
        )
    }

    private static func secureLocal(_ kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .credential,
            cloudInclusion: .secureLocalOnly,
            retentionRule: .keychainOnly,
            conflictPolicy: .localOnly,
            exportableByUser: false,
            deletedWithUserData: true
        )
    }

    private static func derivedLocal(_ kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .derived,
            cloudInclusion: .deriveOnDevice,
            retentionRule: .rebuildFromTrustedRecords,
            conflictPolicy: .rebuildFromTrustedRecords,
            exportableByUser: false,
            deletedWithUserData: false
        )
    }

    private static func diagnosticLocal(_ kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .diagnostic,
            cloudInclusion: .localOnly,
            retentionRule: .privacyReviewedAggregateOnly,
            conflictPolicy: .localOnly,
            exportableByUser: false,
            deletedWithUserData: true
        )
    }

    private static func localOnlyPolicy(for kind: SyncableRecordKind) -> CloudSyncRecordPolicy {
        CloudSyncRecordPolicy(
            recordKind: kind,
            trustLevel: .temporary,
            cloudInclusion: .localOnly,
            retentionRule: .discardAfterScan,
            conflictPolicy: .localOnly,
            exportableByUser: false,
            deletedWithUserData: true
        )
    }
}

public struct SyncEnvelope: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var recordKind: SyncableRecordKind
    public var trustedRecordID: UUID?
    public var modifiedAt: Date
    public var modifiedByDeviceID: String
    public var isDeleted: Bool

    public init(
        id: String,
        recordKind: SyncableRecordKind,
        trustedRecordID: UUID? = nil,
        modifiedAt: Date,
        modifiedByDeviceID: String,
        isDeleted: Bool = false
    ) throws {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CloudSyncValidationError.emptyRecordIdentifier
        }
        guard !modifiedByDeviceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CloudSyncValidationError.emptyDeviceIdentifier
        }

        self.id = id
        self.recordKind = recordKind
        self.trustedRecordID = trustedRecordID
        self.modifiedAt = modifiedAt
        self.modifiedByDeviceID = modifiedByDeviceID
        self.isDeleted = isDeleted
    }
}

public enum SyncConflictOutcome: Equatable, Sendable {
    case acceptLocal
    case acceptRemote
    case keepBothForReview
    case ignoreBecauseLocalOnly
}

public enum LocalFirstConflictResolver {
    public static func resolve(
        local: SyncEnvelope,
        remote: SyncEnvelope,
        using policy: CloudSyncPolicy = CloudSyncPolicy()
    ) -> SyncConflictOutcome {
        let recordPolicy = policy.policy(for: local.recordKind)
        guard recordPolicy.syncsToCloud, local.recordKind == remote.recordKind else {
            return .ignoreBecauseLocalOnly
        }

        switch recordPolicy.conflictPolicy {
        case .mergeTrustedFields:
            if local.isDeleted || remote.isDeleted {
                return local.modifiedAt >= remote.modifiedAt ? .acceptLocal : .acceptRemote
            }
            return local.modifiedAt >= remote.modifiedAt ? .acceptLocal : .acceptRemote
        case .keepCopiesForReview:
            return .keepBothForReview
        case .localOnly, .rebuildFromTrustedRecords:
            return .ignoreBecauseLocalOnly
        }
    }
}

public enum BackupRestoreState: String, CaseIterable, Codable, Equatable, Sendable {
    case notConfigured
    case migratingLocalOnlyData
    case idle
    case syncing
    case offlineQueued
    case needsUserRecovery
    case restoreComplete
}

public struct BackupRestorePlan: Codable, Equatable, Sendable {
    public var state: BackupRestoreState
    public var uploadRecordKinds: [SyncableRecordKind]
    public var localOnlyRecordKinds: [SyncableRecordKind]
    public var requiresUserConsent: Bool

    public init(
        state: BackupRestoreState,
        uploadRecordKinds: [SyncableRecordKind],
        localOnlyRecordKinds: [SyncableRecordKind],
        requiresUserConsent: Bool
    ) {
        self.state = state
        self.uploadRecordKinds = uploadRecordKinds
        self.localOnlyRecordKinds = localOnlyRecordKinds
        self.requiresUserConsent = requiresUserConsent
    }

    public static func migrationFromLocalOnlyData(
        using policy: CloudSyncPolicy = CloudSyncPolicy()
    ) -> BackupRestorePlan {
        BackupRestorePlan(
            state: .migratingLocalOnlyData,
            uploadRecordKinds: policy.trustedCloudRecordKinds,
            localOnlyRecordKinds: SyncableRecordKind.allCases.filter { !policy.policy(for: $0).syncsToCloud },
            requiresUserConsent: true
        )
    }
}

public enum CloudSyncRecoveryAction: String, Codable, Equatable, Sendable {
    case enableICloud
    case retrySync
    case reviewConflicts
    case keepUsingOffline
    case restoreFromBackup
}

public struct CloudSyncStatusSummary: Codable, Equatable, Sendable {
    public var state: BackupRestoreState
    public var lastSuccessfulSyncAt: Date?
    public var pendingTrustedMutationCount: Int
    public var recoveryActions: [CloudSyncRecoveryAction]

    public init(
        state: BackupRestoreState,
        lastSuccessfulSyncAt: Date? = nil,
        pendingTrustedMutationCount: Int = 0,
        recoveryActions: [CloudSyncRecoveryAction]? = nil
    ) {
        self.state = state
        self.lastSuccessfulSyncAt = lastSuccessfulSyncAt
        self.pendingTrustedMutationCount = pendingTrustedMutationCount
        self.recoveryActions = recoveryActions ?? Self.defaultRecoveryActions(for: state)
    }

    public static func defaultRecoveryActions(for state: BackupRestoreState) -> [CloudSyncRecoveryAction] {
        switch state {
        case .notConfigured:
            return [.enableICloud, .keepUsingOffline]
        case .migratingLocalOnlyData, .syncing:
            return []
        case .idle, .restoreComplete:
            return []
        case .offlineQueued:
            return [.keepUsingOffline, .retrySync]
        case .needsUserRecovery:
            return [.reviewConflicts, .restoreFromBackup, .retrySync]
        }
    }
}

public enum UserDataDeletionScope: String, Codable, Equatable, Sendable {
    case localDevice
    case iCloudPrivateDatabase
    case gmailToken
    case privacyReviewedDiagnostics
}

public struct UserDataDeletionPlan: Codable, Equatable, Sendable {
    public var scopes: [UserDataDeletionScope]
    public var recordKindsToDelete: [SyncableRecordKind]

    public init(scopes: [UserDataDeletionScope], policy: CloudSyncPolicy = CloudSyncPolicy()) throws {
        guard !scopes.isEmpty else {
            throw CloudSyncValidationError.invalidDeletionScope
        }

        self.scopes = scopes
        self.recordKindsToDelete = SyncableRecordKind.allCases.filter {
            policy.policy(for: $0).deletedWithUserData
        }
    }
}

public struct UserDataExportManifest: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var requestedAt: Date
    public var includedRecordKinds: [SyncableRecordKind]
    public var excludedRecordKinds: [SyncableRecordKind]

    public init(
        id: String,
        requestedAt: Date,
        policy: CloudSyncPolicy = CloudSyncPolicy()
    ) throws {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CloudSyncValidationError.emptyExportRequestIdentifier
        }

        self.id = id
        self.requestedAt = requestedAt
        self.includedRecordKinds = SyncableRecordKind.allCases.filter {
            policy.policy(for: $0).exportableByUser
        }
        self.excludedRecordKinds = SyncableRecordKind.allCases.filter {
            !policy.policy(for: $0).exportableByUser
        }
    }
}
