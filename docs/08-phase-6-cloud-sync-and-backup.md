# Phase 6 - Cloud Sync And Backup

iCloud-first backup and sync for trusted BudgetPal records, without weakening the local-first trust model or requiring a custom backend for basic budgeting.

## Phase Status

Status: In Progress
Last Updated: 2026-05-09
Owner: AI/User

## Scope

Phase 6 protects user-created and user-confirmed structured budgeting records through backup, restore, and optional multi-device sync. Gmail remains the only email provider currently in scope. Outlook, Microsoft OAuth, broad provider expansion, and custom-backend-required basic budgeting are intentionally deferred.

Safe to Spend must continue to use trusted records only. Raw Gmail content, parser candidates, AI-assisted proposals, raw AI payloads, and Gmail OAuth tokens must not become cloud source-of-truth records.

## Recommended Sync Approach

Use iCloud/CloudKit private database sync for basic budgeting backup and restore.

- Sync trusted records: income, bills, expenses, categories, budget periods, paid/unpaid state changes, and reminder preferences.
- Keep proposed and temporary records local-only by default: `ProposedFinancialRecord`, review queue state, source references, parser candidates, AI-assisted proposals, raw Gmail content, raw AI payloads, and scan candidates.
- Store credential material securely in Keychain and do not sync OAuth tokens as BudgetPal records.
- Rebuild derived values such as Safe to Spend, upcoming bills, summaries, and dashboard states from trusted records on each device.
- Use local-first conflict handling: keep the local app usable offline, sync queued trusted mutations later, and surface ambiguous duplicate financial records for user review.
- Do not introduce a custom backend for basic budgeting unless a later product decision documents the feature need, data model, encryption, deletion/export behavior, and privacy tradeoffs.

## Current Data Model Audit

Trusted records:

- `Income`, `Bill`, `Expense`, `BudgetCategory`, `BudgetPeriod`, `PaymentState`, and recurrence/category links in `Sources/BudgetPalCore/FinanceModels.swift`.
- User-confirmed structured records produced by `ProposedRecordReviewQueue.confirm(...)` as `TrustedFinancialRecord` in `Sources/BudgetPalCore/EmailParsingAndReview.swift`.

Proposed or temporary records:

- `ProposedFinancialRecord`, `ReviewQueueItem`, `ProposedRecordReviewState`, `ParserConfidence`, duplicate keys, and review attention flags in `Sources/BudgetPalCore/EmailIngestionModels.swift` and `Sources/BudgetPalCore/EmailParsingAndReview.swift`.
- `FinanceEmailCandidate` and `EmailMessageContent`, which may carry raw sender, subject, snippet, or body text while parsing.

Records that need sync:

- Trusted structured budgeting records only: income, bills, expenses, categories, budget periods, paid/unpaid state changes, and reminder preferences.

Records that should stay local only:

- Proposed records, parser candidates, AI-assisted proposals, raw Gmail content, raw AI payloads, Gmail OAuth token state, Safe to Spend snapshots, analytics events, crash breadcrumbs, support diagnostics, and raw support text.

Deletion/export obligations:

- User deletion must cover local trusted records, local proposals, local raw/transient data, Keychain token state, iCloud private database trusted records, and privacy-reviewed diagnostics where retained.
- User export should include structured trusted records and reviewable proposed records/source references where retained, but exclude raw Gmail content, raw AI payloads, OAuth tokens, derived Safe to Spend snapshots, and internal diagnostics.

## Checklist

- [x] Document Phase 6 sync decision
  - Context: Cloud sync and backup affects product scope, privacy, storage, deletion, export, and backend obligations.
  - Done when: The recommended iCloud/custom-backend approach is recorded before coding.
  - Notes: Added Phase 6 iCloud-first and restore/conflict decisions to `docs/07-open-questions-and-decisions.md` on 2026-05-08. Moved the old Phase 1 cloud-backup question into the decision log because cloud backup is now Phase 6 scope.

- [x] Audit existing data model trust boundaries
  - Context: Sync must not blur trusted records with proposals, raw Gmail content, parser candidates, or AI output.
  - Done when: Trusted, proposed, temporary, syncable, local-only, deletion, and export categories are documented.
  - Notes: Audit documented in this file under `Current Data Model Audit`, with source evidence in `Sources/BudgetPalCore/FinanceModels.swift`, `Sources/BudgetPalCore/EmailIngestionModels.swift`, and `Sources/BudgetPalCore/EmailParsingAndReview.swift`.

- [x] Add core sync and backup policy contracts
  - Context: The repository has a Swift package and Xcode iOS Simulator app shell, but no CloudKit wiring yet.
  - Done when: Core types define trusted-record sync policy, local-only proposal/raw-content policy, backup migration, conflict handling, deletion, export, and sync status concepts.
  - Notes: Implemented `CloudSyncPolicy`, `CloudSyncRecordPolicy`, `SyncEnvelope`, `LocalFirstConflictResolver`, `BackupRestorePlan`, `CloudSyncStatusSummary`, `UserDataDeletionPlan`, and `UserDataExportManifest` in `Sources/BudgetPalCore/CloudSyncBackupModels.swift`. Covered by `Tests/BudgetPalCoreTests/CloudSyncBackupModelsTests.swift`.

- [ ] Implement iCloud/CloudKit persistence adapter
  - Context: Core contracts need app-level CloudKit integration once an iOS target and persistence framework exist.
  - Done when: Trusted records sync through the user's private iCloud database, local changes queue offline, and restore can hydrate local storage.
  - Notes: Deferred. The repo now contains an Xcode iOS Simulator app shell and file-backed persistence for Phase 1 testing, but it still has no CloudKit entitlements, CloudKit container, or CloudKit persistence adapter.

- [ ] Implement backup and restore UI
  - Context: Users need understandable setup, status, restore, retry, conflict, and recovery flows.
  - Done when: The app shows iCloud availability, last sync time, offline queued changes, restore progress, conflicts needing review, and recovery actions.
  - Notes: Settings now exposes trusted-record sync state and local export/delete controls backed by core manifests. This remains unchecked until CloudKit availability, restore, retry, conflict review, and recovery actions are fully wired.

- [ ] Implement local-first conflict handling in persistence
  - Context: Core conflict policy must be applied to real stored records and tombstones.
  - Done when: Conflicting trusted changes are merged or selected deterministically, ambiguous duplicates are reviewable, and proposed/raw content cannot overwrite trusted records.
  - Notes: Core resolver exists in `Sources/BudgetPalCore/CloudSyncBackupModels.swift`; real persistence integration remains.

- [ ] Implement account, deletion, and export flows
  - Context: Cloud data increases user control and privacy obligations.
  - Done when: Users can delete local data, delete iCloud private database data, disconnect Gmail token state, and export structured retained records.
  - Notes: Core deletion/export manifests exist, and Settings now includes local delete and export-manifest preview controls. iCloud private database deletion, Gmail token deletion, and production export file generation remain.

- [ ] Implement encryption and secure storage
  - Context: Financial data, Gmail token state, and proposal history are sensitive.
  - Done when: Local persistence uses iOS Data Protection, token material is in Keychain, iCloud trusted records follow CloudKit private database protections, and no raw Gmail/AI payloads are synced.
  - Notes:

- [ ] Implement migration from local-only data
  - Context: Existing users may enable iCloud after using BudgetPal locally.
  - Done when: The app asks for consent, uploads only trusted records, leaves local-only proposal/raw/token data local, and can resume after interruption.
  - Notes: Core migration plan exists in `BackupRestorePlan.migrationFromLocalOnlyData()` with tests in `Tests/BudgetPalCoreTests/CloudSyncBackupModelsTests.swift`; app-level migration remains.

- [ ] Implement offline behavior
  - Context: BudgetPal must remain usable when iCloud or the network is unavailable.
  - Done when: Users can view and edit trusted records offline, queued changes sync later, Safe to Spend remains local and deterministic, and status UI explains pending sync.
  - Notes:

- [ ] Update privacy documentation
  - Context: Cloud sync and backup changes privacy disclosures and support language.
  - Done when: In-app copy, App Store privacy mapping, support diagnostics, deletion, export, and sync consent copy reflect Phase 6 storage boundaries.
  - Notes: Architecture storage boundaries updated in `docs/05-technical-architecture.md`; app copy and App Store materials remain.

- [x] Add Phase 6 tests
  - Context: Sync and backup rules need regression protection before CloudKit wiring exists.
  - Done when: Tests cover trusted-record policy, local-only proposal/raw-content policy, migration, conflict handling, deletion, export, and validation.
  - Notes: Added `Tests/BudgetPalCoreTests/CloudSyncBackupModelsTests.swift`. Run `swift test` after implementation changes.

## Risks / Dead Code Watch

- Risk: A custom backend is introduced for basic budgeting without a documented product reason.
- Why it matters: This would add account, deletion, breach, operations, and privacy obligations that iCloud private database sync avoids.
- Mitigation: Keep custom backend deferred unless a later decision records the exact feature need and privacy model.

- Risk: Proposed records or raw Gmail content are synced because they look useful for cross-device review.
- Why it matters: Parser and AI output are untrusted and may contain sensitive provider-derived data.
- Mitigation: Keep proposals and raw content local-only by default; require a new consent, minimization, retention, and encryption decision before changing that.

- Risk: Safe to Spend is restored as a stale cloud snapshot.
- Why it matters: Safe to Spend must reflect trusted records on the current device, not cached derived state.
- Mitigation: Rebuild Safe to Spend locally after restore and keep snapshots out of cloud sync.

- Risk: Core sync models are mistaken for working CloudKit sync.
- Why it matters: `CloudSyncBackupModels.swift` defines policy and behavior contracts only. It does not create an iOS target, CloudKit container, entitlements, local persistence adapter, or sync UI.
- Mitigation: Keep CloudKit adapter, UI, secure storage, migration, offline, and privacy checklist items unchecked until implemented and tested.
