import XCTest
@testable import BudgetPalCore

final class CloudSyncBackupModelsTests: XCTestCase {
    func testDefaultPolicyUsesProfileBackendForTrustedRecordsOnly() {
        let policy = CloudSyncPolicy()

        XCTAssertEqual(policy.backendDecision, .customProfileBackend)
        XCTAssertTrue(policy.safeToSpendUsesTrustedRecordsOnly)
        XCTAssertTrue(policy.rawGmailContentSyncRequiresNewDecision)
        XCTAssertEqual(
            Set(policy.trustedCloudRecordKinds),
            Set([
                .income,
                .incomeAmountOverride,
                .bill,
                .expense,
                .category,
                .budgetPeriod,
                .paymentStateChange,
                .reminderPreference,
                .budgetPreferences,
                .accountProfile,
                .merchantWatchlist
            ])
        )
        XCTAssertEqual(policy.policy(for: .income).trustLevel, .trusted)
        XCTAssertEqual(policy.policy(for: .income).cloudInclusion, .syncToProfileBackend)
        XCTAssertEqual(policy.policy(for: .merchantWatchlist).cloudInclusion, .syncToProfileBackend)
        XCTAssertEqual(policy.policy(for: .proposedFinancialRecord).cloudInclusion, .localOnly)
        XCTAssertEqual(policy.policy(for: .aiAssistedProposal).cloudInclusion, .localOnly)
        XCTAssertEqual(policy.policy(for: .rawEmailContent).retentionRule, .discardAfterScan)
        XCTAssertEqual(policy.policy(for: .gmailOAuthToken).cloudInclusion, .secureLocalOnly)
        XCTAssertEqual(policy.policy(for: .safeToSpendSnapshot).retentionRule, .rebuildFromTrustedRecords)
    }

    func testMigrationFromLocalOnlyDataUploadsOnlyTrustedRecordsAfterConsent() {
        let plan = BackupRestorePlan.migrationFromLocalOnlyData()

        XCTAssertEqual(plan.state, .migratingLocalOnlyData)
        XCTAssertTrue(plan.requiresUserConsent)
        XCTAssertTrue(plan.uploadRecordKinds.contains(.income))
        XCTAssertTrue(plan.uploadRecordKinds.contains(.bill))
        XCTAssertFalse(plan.uploadRecordKinds.contains(.proposedFinancialRecord))
        XCTAssertFalse(plan.uploadRecordKinds.contains(.rawEmailContent))
        XCTAssertTrue(plan.localOnlyRecordKinds.contains(.reviewQueueState))
        XCTAssertTrue(plan.localOnlyRecordKinds.contains(.gmailOAuthToken))
    }

    func testConflictResolverKeepsLocalFirstBehaviorForTrustedRecords() throws {
        let older = try date("2026-05-08T10:00:00Z")
        let newer = try date("2026-05-08T11:00:00Z")
        let local = try SyncEnvelope(
            id: "bill-1",
            recordKind: .bill,
            trustedRecordID: UUID(),
            modifiedAt: newer,
            modifiedByDeviceID: "iphone"
        )
        let remote = try SyncEnvelope(
            id: "bill-1",
            recordKind: .bill,
            trustedRecordID: local.trustedRecordID,
            modifiedAt: older,
            modifiedByDeviceID: "ipad"
        )

        XCTAssertEqual(
            LocalFirstConflictResolver.resolve(local: local, remote: remote),
            .acceptLocal
        )
    }

    func testConflictResolverIgnoresLocalOnlyProposals() throws {
        let local = try SyncEnvelope(
            id: "proposal-1",
            recordKind: .proposedFinancialRecord,
            modifiedAt: try date("2026-05-08T10:00:00Z"),
            modifiedByDeviceID: "iphone"
        )
        let remote = try SyncEnvelope(
            id: "proposal-1",
            recordKind: .proposedFinancialRecord,
            modifiedAt: try date("2026-05-08T11:00:00Z"),
            modifiedByDeviceID: "ipad"
        )

        XCTAssertEqual(
            LocalFirstConflictResolver.resolve(local: local, remote: remote),
            .ignoreBecauseLocalOnly
        )
    }

    func testDeletionPlanCoversCloudLocalTokensAndDiagnostics() throws {
        let plan = try UserDataDeletionPlan(
            scopes: [.localDevice, .iCloudPrivateDatabase, .gmailToken, .privacyReviewedDiagnostics]
        )

        XCTAssertTrue(plan.recordKindsToDelete.contains(.income))
        XCTAssertTrue(plan.recordKindsToDelete.contains(.proposedFinancialRecord))
        XCTAssertTrue(plan.recordKindsToDelete.contains(.gmailOAuthToken))
        XCTAssertTrue(plan.recordKindsToDelete.contains(.analyticsEvent))
        XCTAssertFalse(plan.recordKindsToDelete.contains(.safeToSpendSnapshot))

        XCTAssertThrowsError(try UserDataDeletionPlan(scopes: [])) { error in
            XCTAssertEqual(error as? CloudSyncValidationError, .invalidDeletionScope)
        }
    }

    func testSyncStatusModelsOfflineAndRecoveryActions() {
        let offline = CloudSyncStatusSummary(
            state: .offlineQueued,
            pendingTrustedMutationCount: 3
        )
        let recovery = CloudSyncStatusSummary(state: .needsUserRecovery)

        XCTAssertEqual(offline.pendingTrustedMutationCount, 3)
        XCTAssertEqual(offline.recoveryActions, [.keepUsingOffline, .retrySync])
        XCTAssertEqual(recovery.recoveryActions, [.reviewConflicts, .restoreFromBackup, .retrySync])
        XCTAssertTrue(BackupRestoreState.allCases.contains(.restoreComplete))
    }

    func testExportManifestIncludesStructuredRecordsAndExcludesRawContent() throws {
        let manifest = try UserDataExportManifest(
            id: "export-1",
            requestedAt: try date("2026-05-08T12:00:00Z")
        )

        XCTAssertTrue(manifest.includedRecordKinds.contains(.income))
        XCTAssertTrue(manifest.includedRecordKinds.contains(.expense))
        XCTAssertTrue(manifest.includedRecordKinds.contains(.proposedFinancialRecord))
        XCTAssertTrue(manifest.includedRecordKinds.contains(.emailSourceReference))
        XCTAssertFalse(manifest.includedRecordKinds.contains(.rawEmailContent))
        XCTAssertFalse(manifest.includedRecordKinds.contains(.gmailOAuthToken))
        XCTAssertTrue(manifest.excludedRecordKinds.contains(.rawAIPayload))
    }

    func testSyncEnvelopeValidation() throws {
        XCTAssertThrowsError(
            try SyncEnvelope(
                id: " ",
                recordKind: .income,
                modifiedAt: Date(),
                modifiedByDeviceID: "iphone"
            )
        ) { error in
            XCTAssertEqual(error as? CloudSyncValidationError, .emptyRecordIdentifier)
        }

        XCTAssertThrowsError(
            try SyncEnvelope(
                id: "income-1",
                recordKind: .income,
                modifiedAt: Date(),
                modifiedByDeviceID: ""
            )
        ) { error in
            XCTAssertEqual(error as? CloudSyncValidationError, .emptyDeviceIdentifier)
        }
    }

    private func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }
}
