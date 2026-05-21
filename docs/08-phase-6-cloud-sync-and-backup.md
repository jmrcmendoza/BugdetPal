# Phase 6 - Cloud Sync And Backup

BudgetPal account profile backup and sync for trusted records and watched merchants, without weakening the local-first trust model or syncing raw Gmail/AI data.

## Phase Status

Status: In Progress
Last Updated: 2026-05-20
Owner: AI/User

## Scope

Phase 6 protects user-created and user-confirmed structured budgeting records through backup, restore, and optional multi-device sync using BudgetPal profiles. Gmail remains the only email provider currently in scope. Outlook, Microsoft OAuth, and broad provider expansion remain deferred.

Safe to Spend must continue to use trusted records only. Raw Gmail content, parser candidates, AI-assisted proposals, raw AI payloads, and Gmail OAuth tokens must not become cloud source-of-truth records.

## Recommended Sync Approach

Use Supabase Auth email/password plus Supabase Postgres for BudgetPal account profiles.

- Sync trusted records: income, bills, expenses, categories, budget periods, paid/unpaid state changes, reminder preferences, core budget preferences, account profile metadata, and watched merchants.
- Keep proposed and temporary records local-only by default: `ProposedFinancialRecord`, review queue state, source references, parser candidates, AI-assisted proposals, raw Gmail content, raw AI payloads, and scan candidates.
- Store Supabase sessions and Gmail credential material securely in Keychain; do not sync OAuth tokens as BudgetPal records.
- Rebuild derived values such as Safe to Spend, upcoming bills, summaries, and dashboard states from trusted records on each device.
- Use local-first conflict handling: keep the local app usable offline, sync queued trusted mutations later, and surface ambiguous duplicate financial records for user review.
- Enforce user ownership with Supabase row-level security. The initial schema lives in `docs/supabase-profile-sync.sql`.

## Current Data Model Audit

Trusted records:

- `Income`, `Bill`, `Expense`, `BudgetCategory`, `BudgetPeriod`, `PaymentState`, and recurrence/category links in `Sources/BudgetPalCore/FinanceModels.swift`.
- User-confirmed structured records produced by `ProposedRecordReviewQueue.confirm(...)` as `TrustedFinancialRecord` in `Sources/BudgetPalCore/EmailParsingAndReview.swift`.

Proposed or temporary records:

- `ProposedFinancialRecord`, `ReviewQueueItem`, `ProposedRecordReviewState`, `ParserConfidence`, duplicate keys, and review attention flags in `Sources/BudgetPalCore/EmailIngestionModels.swift` and `Sources/BudgetPalCore/EmailParsingAndReview.swift`.
- `FinanceEmailCandidate` and `EmailMessageContent`, which may carry raw sender, subject, snippet, or body text while parsing.

Records that need sync:

- Trusted structured budgeting records and watched merchants only: income, bills, expenses, categories, budget periods, paid/unpaid state changes, reminder preferences, core preferences, profile metadata, and merchant watchlist entries.

Records that should stay local only:

- Proposed records, parser candidates, AI-assisted proposals, raw Gmail content, raw AI payloads, Gmail OAuth token state, Safe to Spend snapshots, analytics events, crash breadcrumbs, support diagnostics, and raw support text.

Deletion/export obligations:

- User deletion must cover local trusted records, local proposals, local raw/transient data, Keychain token state, Supabase trusted records/tombstones, and privacy-reviewed diagnostics where retained.
- User export should include structured trusted records and reviewable proposed records/source references where retained, but exclude raw Gmail content, raw AI payloads, OAuth tokens, derived Safe to Spend snapshots, and internal diagnostics.

## Checklist

- [x] Document Phase 6 sync decision
  - Context: Cloud sync and backup affects product scope, privacy, storage, deletion, export, and backend obligations.
  - Done when: The recommended custom-profile approach is recorded before coding.
  - Notes: Updated Phase 6 to Supabase-backed account profiles on 2026-05-20 after deciding that shared watched merchants make cross-device BudgetPal profiles useful.

- [x] Audit existing data model trust boundaries
  - Context: Sync must not blur trusted records with proposals, raw Gmail content, parser candidates, or AI output.
  - Done when: Trusted, proposed, temporary, syncable, local-only, deletion, and export categories are documented.
  - Notes: Audit documented in this file under `Current Data Model Audit`, with source evidence in `Sources/BudgetPalCore/FinanceModels.swift`, `Sources/BudgetPalCore/EmailIngestionModels.swift`, and `Sources/BudgetPalCore/EmailParsingAndReview.swift`.

- [x] Add core sync and backup policy contracts
  - Context: The repository has a Swift package and Xcode iOS Simulator app shell, with Supabase profile service boundaries now present.
  - Done when: Core types define trusted-record sync policy, local-only proposal/raw-content policy, backup migration, conflict handling, deletion, export, and sync status concepts.
  - Notes: Implemented `CloudSyncPolicy`, `CloudSyncRecordPolicy`, `SyncEnvelope`, `LocalFirstConflictResolver`, `BackupRestorePlan`, `CloudSyncStatusSummary`, `UserDataDeletionPlan`, and `UserDataExportManifest` in `Sources/BudgetPalCore/CloudSyncBackupModels.swift`. Covered by `Tests/BudgetPalCoreTests/CloudSyncBackupModelsTests.swift`.

- [x] Implement Supabase profile sync adapter
  - Context: Account profiles need app-level auth, session storage, pull/push, and restore behavior.
  - Done when: Trusted records sync through Supabase Auth/Postgres, local changes remain usable offline, and restore can hydrate local storage.
  - Notes: Added `ProfileSyncService`, `SupabaseProfileSyncService`, Keychain session storage, active-record/tombstone pull, queued mutation push, and `docs/supabase-profile-sync.sql`. Production deployment requires the `delete-account` Edge Function and `SUPABASE_SERVICE_ROLE_KEY` secret.

- [ ] Implement backup and restore UI
  - Context: Users need understandable setup, status, restore, retry, conflict, and recovery flows.
  - Done when: The app shows profile status, last sync time, offline queued changes, restore progress, conflicts needing review, and recovery actions.
  - Notes: Settings now exposes profile email, sync state, manual sync, sign out, delete profile/local data, and local export/delete controls. Conflict review and richer recovery actions remain.

- [ ] Implement local-first conflict handling in persistence
  - Context: Core conflict policy must be applied to real stored records and tombstones.
  - Done when: Conflicting trusted changes are merged or selected deterministically, ambiguous duplicates are reviewable, and proposed/raw content cannot overwrite trusted records.
  - Notes: Core resolver exists in `Sources/BudgetPalCore/CloudSyncBackupModels.swift`; profile sync now applies active records and tombstones by timestamp and queues local trusted mutations. Ambiguous duplicate review UI remains.

- [ ] Implement account, deletion, and export flows
  - Context: Cloud data increases user control and privacy obligations.
  - Done when: Users can delete local data, delete Supabase profile data, disconnect Gmail token state, and export structured retained records.
  - Notes: Profile sign-in/sign-up/sign-out are wired. Account deletion now calls the `delete-account` Supabase Edge Function, which verifies the caller, deletes profile rows, and deletes the Auth user using a service-role secret. Export remains manifest-only.

- [ ] Implement encryption and secure storage
  - Context: Financial data, Gmail token state, and proposal history are sensitive.
  - Done when: Local persistence uses iOS Data Protection, token material is in Keychain, Supabase trusted records use RLS, and no raw Gmail/AI payloads are synced.
  - Notes:

- [ ] Implement migration from local-only data
  - Context: Existing users may create a BudgetPal profile after using BudgetPal locally.
  - Done when: The app asks for consent, uploads only trusted records, leaves local-only proposal/raw/token data local, and can resume after interruption.
  - Notes: Core migration plan exists in `BackupRestorePlan.migrationFromLocalOnlyData()` with tests in `Tests/BudgetPalCoreTests/CloudSyncBackupModelsTests.swift`; app-level migration remains.

- [ ] Implement offline behavior
  - Context: BudgetPal must remain usable when Supabase or the network is unavailable.
  - Done when: Users can view and edit trusted records offline, queued changes sync later, Safe to Spend remains local and deterministic, and status UI explains pending sync.
  - Notes: Trusted local mutations are now persisted in `pendingProfileSyncRecords`, failed pushes remain queued, and Settings shows offline queued status. Broader recovery UI remains.

- [ ] Update privacy documentation
  - Context: Cloud sync and backup changes privacy disclosures and support language.
  - Done when: In-app copy, App Store privacy mapping, support diagnostics, deletion, export, and sync consent copy reflect Phase 6 storage boundaries.
  - Notes: App Store privacy mapping now accounts for profile-linked financial/contact info, support copy distinguishes profile deletion from local deletion and Gmail disconnect, and Phase 4/6 docs reflect Supabase profile deletion. Final App Store Connect metadata remains.

- [x] Add Phase 6 tests
  - Context: Sync and backup rules need regression protection before production profile sync is enabled.
  - Done when: Tests cover trusted-record policy, local-only proposal/raw-content policy, migration, conflict handling, deletion, export, and validation.
  - Notes: Added `Tests/BudgetPalCoreTests/CloudSyncBackupModelsTests.swift`. Run `swift test` after implementation changes.

## Risks / Dead Code Watch

- Risk: The custom profile backend expands beyond trusted records and watched merchants.
- Why it matters: This would add privacy, deletion, breach, operations, and support obligations that the current narrow sync boundary avoids.
- Mitigation: Keep proposals, raw Gmail, AI payloads, tokens, and derived snapshots local-only unless a later decision records explicit consent, retention, deletion/export, and encryption behavior.

- Risk: Proposed records or raw Gmail content are synced because they look useful for cross-device review.
- Why it matters: Parser and AI output are untrusted and may contain sensitive provider-derived data.
- Mitigation: Keep proposals and raw content local-only by default; require a new consent, minimization, retention, and encryption decision before changing that.

- Risk: Safe to Spend is restored as a stale cloud snapshot.
- Why it matters: Safe to Spend must reflect trusted records on the current device, not cached derived state.
- Mitigation: Rebuild Safe to Spend locally after restore and keep snapshots out of cloud sync.

- Risk: The checked-in Supabase client is mistaken for production-ready account deletion.
- Why it matters: Client-side delete can tombstone synced rows, but deleting the Supabase Auth user requires privileged server-side support.
- Mitigation: Add a Supabase Edge Function for account deletion before calling the profile feature complete.
