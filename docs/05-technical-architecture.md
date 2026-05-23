# Technical Architecture

BudgetPal is a native iOS budgeting app with a SwiftUI-first interface, local-first trusted financial state, and privacy-first hybrid services for integrations that cannot be fully local.

## Platform

- Primary platform: native iOS.
- UI approach: SwiftUI-first.
- Initial product: iPhone-first unless a later decision adds iPad-specific layouts.
- Deferred platforms: Android and web.

## Architecture Goals

- Keep trusted financial records local-first where practical.
- Keep external data integrations explicit, consented, and review-based.
- Separate proposed records from confirmed records.
- Make Safe to Spend deterministic and testable.
- Keep provider-specific ingestion code away from the core budgeting model.
- Avoid requiring a backend for Phase 1.

## Suggested App Layers

- Presentation: SwiftUI screens, navigation, form state, dashboard components, and review queue UI.
- Domain: income, bill, expense, category, budget period, paid/unpaid state, recurrence, and Safe to Spend calculation.
- Insights: deterministic spending trends, bill increase detection, cash-crunch warnings, category suggestions, recurring-charge insights, Safe to Spend forecasts, unusual spending detection, user insight settings, explainable detail payloads, and privacy-safe reminder suggestions derived from trusted records.
- Persistence: local storage for trusted records, app settings, and review/proposal state when needed.
- Cloud sync and backup: BudgetPal account profile sync through Supabase Auth and Postgres for trusted records and watched merchants only, with local-first operation.
- Integration: Gmail OAuth, provider sync jobs, email metadata retrieval, parser pipeline, and future Outlook support.
- AI boundary: optional extraction assistance that returns proposed fields, never trusted financial state.
- Support services: analytics, crash reporting, support flow, and privacy/deletion flows when introduced.

Phase 4 core launch-readiness contracts now live in `BudgetPalCore`:

- `LaunchPrivacyModels.swift` defines privacy-safe launch signals and rejects sensitive labels such as raw amounts, balances, merchant/payee labels, raw email payload terms, tokens, parser/AI payloads, and support text.
- `LaunchAnalyticsModels.swift` routes analytics through `LaunchSignalAnalyticsAdapter` so providers receive only privacy-reviewed analytics events.
- `LaunchCrashReportingModels.swift` routes crash breadcrumbs and custom keys through privacy-reviewed launch signals.
- `LaunchSupportModels.swift` defines privacy-safe support diagnostics and deletion/disconnect guidance without raw support message text.
- `LaunchReadinessModels.swift` defines external beta readiness checks and uses iPhone 12 Pro as the primary launch QA device.
- `LaunchTestFlightModels.swift`, `LaunchAppStorePrivacyModels.swift`, and `LaunchMonitoringModels.swift` define provider-neutral readiness, privacy disclosure, and post-launch monitoring contracts.

These are core contracts only. They do not replace TestFlight upload, App Store Connect metadata, analytics SDK configuration, crash symbolication, in-app support UI, accessibility QA, or launch QA.

## Privacy-First Hybrid Data Flow

Trusted financial state:

1. User creates or confirms income, bills, expenses, and categories.
2. Records are stored locally first where practical.
3. Safe to Spend reads only trusted structured records.

Email-derived proposals:

1. User connects Gmail with OAuth and chooses scan boundaries.
2. Integration retrieves only permitted message metadata and content needed for parsing.
3. Parser creates proposed records.
4. User reviews, edits, confirms, rejects, or merges proposals.
5. Confirmed proposals become trusted records.
6. Rejected or stale proposals follow retention rules.

AI-assisted extraction:

1. AI may receive minimized, consented, email-derived content only when enabled.
2. AI returns candidate fields and evidence hints.
3. Deterministic validation, duplicate detection, and review rules still apply.
4. User confirmation is required before any AI-assisted proposal affects Safe to Spend.

Activation prerequisite: AI-assisted extraction depends on the core proposed-record and review foundation. As of 2026-05-08, that core foundation exists in `EmailIngestionModels.swift` and `EmailParsingAndReview.swift`: deterministic parser output, confidence reasons, duplicate-aware review queueing, low-confidence and missing-field flags, review actions, and messy-email fixtures. Live Gmail OAuth, discovery, persistence, and review UI remain separate Phase 2 product work.

Cloud sync and backup:

1. User-created or user-confirmed structured records are written locally first.
2. Sync metadata marks trusted record changes, device identity, modification time, and tombstones.
3. Supabase profile sync uploads trusted income, bills, expenses, categories, budget periods, paid/unpaid state changes, reminder preferences, core budget preferences, and watched merchants after user sign-in.
4. Other devices restore from trusted records and rebuild derived values such as Safe to Spend locally.
5. Local-only proposal, parser, AI, Gmail token, raw email, raw AI payload, and diagnostic data remain out of cloud sync unless a later documented decision adds explicit consent, minimization, retention, and tests.
6. Conflicts preserve local usability, merge trusted fields where deterministic, and surface ambiguous duplicates for review instead of silently replacing financial state.

Advanced budgeting intelligence:

1. Insight generation reads only trusted income, bills, expenses, categories, budget periods, and paid/unpaid state.
2. Proposed records, parser candidates, AI-assisted proposals, raw Gmail content, raw AI payloads, and cached Safe to Spend snapshots are excluded from insight facts until a user confirms structured records.
3. Deterministic insight rules run before any AI-generated narrative summary.
4. Category budget suggestions, recurring-charge insights, and reminder suggestions are proposals only and must not create budgets, bills, reminders, or state changes without explicit user action.
5. Safe to Spend forecasts are rebuilt locally from trusted records and remain deterministic/testable.
6. Insight detail surfaces should show calculation inputs and source records that users can inspect.
7. Notification/reminder suggestions may be privacy-safe prompts derived from trusted unpaid bills, but scheduling requires user control and notification permission.

## Local Persistence

Phase 1 should use local persistence for:

- Income records.
- Bill records.
- Expense records.
- Categories.
- Budget period settings.
- Paid/unpaid state.
- Reminder preferences.

Persistence should support:

- App restart recovery.
- Basic migration path.
- Testable round-trips.
- Clear separation between confirmed financial records and future proposed records.

The initial runnable app shell uses file-backed JSON persistence in Application Support through `Sources/BudgetPalApp/BudgetPalStore.swift`. `BudgetPal.xcodeproj` wraps the app shell and `BudgetPalCore` in iOS Simulator-runnable Xcode targets. This is enough for manual local testing and app restart recovery; a production iOS persistence framework can still replace it before TestFlight if SwiftData, Core Data, or SQLite becomes a better fit.

## Cloud Sync And Backup

Phase 6 uses BudgetPal account profiles backed by Supabase Auth email/password and Supabase Postgres. The backend sync scope is intentionally narrow: trusted financial records and watched merchants sync across devices, while Gmail tokens, raw email, parser candidates, AI payloads, pending proposals, and derived Safe to Spend values remain local-only.

Current Phase 6 core contracts live in `Sources/BudgetPalCore/CloudSyncBackupModels.swift`:

- `CloudSyncPolicy` maps each record kind to trust level, cloud inclusion, retention, conflict policy, export behavior, and deletion behavior.
- Trusted syncable records are income, bills, expenses, categories, budget periods, paid/unpaid state changes, reminder preferences, core budget preferences, account profile metadata, and watched merchants.
- Proposed records, review queue state, source references, AI-assisted proposals, parser candidates, raw Gmail content, raw AI payloads, Gmail OAuth tokens, Safe to Spend snapshots, analytics events, crash breadcrumbs, and support diagnostics are not synced as financial truth.
- `BackupRestorePlan` models migration from local-only data by uploading trusted records only after user consent.
- `CloudSyncStatusSummary` models offline queued changes and recovery actions for future status UI.
- `SyncEnvelope` and `LocalFirstConflictResolver` model local-first conflict handling and tombstone-aware latest trusted changes.
- `UserDataDeletionPlan` and `UserDataExportManifest` define deletion/export boundaries for local data, profile backend data, Gmail token state, and privacy-reviewed diagnostics.

Encryption and secure storage strategy:

- Use iOS Data Protection for local persistence and Keychain for Gmail token material.
- Use Supabase Auth, row-level security, TLS, and Postgres storage controls for synced trusted records.
- Do not sync raw Gmail content, raw AI payloads, OAuth tokens, or transient parser inputs.
- If cross-device proposal sync is introduced, require a new decision covering explicit consent, field minimization, retention, deletion, export, and encryption before implementation.

Offline behavior:

- Budgeting, Safe to Spend, record creation/editing/deletion, and review work should remain usable offline.
- Sync should queue trusted record mutations locally and reconcile when iCloud is available.
- Safe to Spend must be recalculated locally from trusted records and never from pending cloud operations, parser candidates, AI proposals, or raw provider content.

## Backend Responsibilities

Phase 1 should not require a backend.

Backend responsibilities:

- OAuth token exchange or secure token support if native-only handling is insufficient.
- Provider sync orchestration if background limits require server assistance.
- Supabase Edge Function AI boundary where server-side redaction, entitlement checks, and OpenAI model access are needed.
- Account deletion and data deletion workflows if cloud storage is introduced.
- Minimal analytics and crash reporting configuration.

Backend should not become the source of truth for unconfirmed email-derived financial state.

For basic budgeting sync and backup, the custom backend is now limited to account profiles and trusted-record sync. It must not become required for offline budgeting or become the source of truth for unconfirmed email-derived financial state.

## Gmail OAuth

Gmail is the first automated ingestion provider. OAuth integration should:

- Use `profile`, `email`, and `https://www.googleapis.com/auth/gmail.readonly` for the first Gmail build. The read-only Gmail scope is intentionally broader than metadata-only access so BudgetPal can run user-controlled Gmail queries and deterministic parsing, but it must never mutate mailbox state.
- Provide clear consent copy before connection.
- Support disconnect and deletion behavior.
- Respect sync boundaries chosen by the user.
- Store token material securely.
- Keep Gmail-specific models separate from core budgeting records.

Outlook is deferred until Gmail ingestion proves the provider abstraction and review workflow.

## AI Parsing Boundary

AI is used for parsing assistance and rule suggestions, not as the accounting source of truth.

AI output must:

- Produce proposed fields only.
- Include confidence or uncertainty signals where practical.
- Pass deterministic validation.
- Go through duplicate detection.
- Require user confirmation before saving.
- Avoid retaining or logging raw sensitive content beyond documented policy.

## iOS Email, Message, And Notification Constraints

iOS apps cannot generally read a user's SMS or iMessage content. BudgetPal should not plan features that depend on scanning Messages.

iOS apps cannot generally read other apps' notifications. BudgetPal should not depend on reading bank, merchant, Gmail, or payment-app notifications from the notification center.

iOS apps cannot freely scan Apple Mail or third-party email apps. Email ingestion should use explicit provider APIs such as Gmail OAuth, with user consent and scoped access.

Local notifications created by BudgetPal can be scheduled for reminders, but they are not a way to inspect other apps' notification content.

## Data Trust Model

- Trusted: user-created records and user-confirmed structured records.
- Untrusted: raw email content, parser candidates, AI candidates, inferred categories, and duplicate suggestions before review.
- Derived: Safe to Spend, upcoming bills, summaries, and dashboard values calculated from trusted records.
- Local-only secure: Gmail OAuth tokens and other credential material stored in Keychain, not exported as raw values and not synced as BudgetPal records.

Phase 2 introduces `ProposedFinancialRecord` in `BudgetPalCore` as an explicitly untrusted record type. It may carry parsed amount, date, merchant/payee, category hint, payment state, source reference, and confidence, but it is not trusted financial state and must not feed Safe to Spend until a later review flow converts a user-confirmed proposal into a trusted `Income`, `Bill`, or `Expense`.

Persistent email source references should store stable provider metadata and hashes instead of raw subjects or body content where practical. Transient parsing candidates may carry sender, subject, and snippet while a scan is running, but debug summaries and persisted source references should minimize sensitive content.

Phase 6 records `EmailMessageSourceReference` and review queue state as local-only by default because they can reveal provider relationships and proposal history. Confirmed structured records may preserve only the user-approved financial fields needed for budgeting.

Phase 7 records advanced insights as derived, UI-ready output from trusted records. `BudgetInsight`, `BudgetInsightDetail`, `BudgetInsightSettings`, `SafeToSpendForecast`, and `AdvancedBudgetingAIBoundaryPolicy` live in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`. Insights are not financial state, and generated forecasts should not be synced or restored as truth.

## Testing Strategy

- Unit tests for domain models, recurrence, paid/unpaid state, and Safe to Spend.
- Persistence round-trip tests for trusted records.
- Parser fixture tests for email ingestion and AI-assisted extraction.
- Review queue tests for confirm, edit, reject, merge, and duplicate behavior.
- Privacy boundary tests where practical, including logging redaction and proposed-versus-confirmed record separation.
- Launch readiness tests for privacy-safe analytics, crash reporting metadata, support diagnostics, TestFlight candidate gates, App Store privacy disclosure mapping, primary-device QA coverage, and post-launch monitoring contracts.
- Cloud sync and backup tests for trusted-record sync policy, local-only proposal and raw-content policy, migration from local-only data, conflict handling, deletion/export boundaries, and offline/status contracts.
- Advanced budgeting intelligence tests for deterministic insight generation, Safe to Spend forecast inputs, user-disabled insight states, proposal labeling, explainable source records, privacy-safe notification suggestions, and AI boundaries.
