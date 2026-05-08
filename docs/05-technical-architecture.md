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
- Persistence: local storage for trusted records, app settings, and review/proposal state when needed.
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

These are core contracts only. They do not replace an iOS app target, TestFlight upload, App Store Connect metadata, analytics SDK configuration, crash symbolication, in-app support UI, accessibility QA, or launch QA.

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

The specific iOS persistence framework should be decided during implementation and recorded in [07-open-questions-and-decisions.md](07-open-questions-and-decisions.md).

## Backend Responsibilities

Phase 1 should not require a backend.

Potential later backend responsibilities:

- OAuth token exchange or secure token support if native-only handling is insufficient.
- Provider sync orchestration if background limits require server assistance.
- AI parsing boundary where server-side redaction, rate limiting, or model access is needed.
- Account deletion and data deletion workflows if cloud storage is introduced.
- Minimal analytics and crash reporting configuration.

Backend should not become the source of truth for unconfirmed email-derived financial state.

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

Phase 2 introduces `ProposedFinancialRecord` in `BudgetPalCore` as an explicitly untrusted record type. It may carry parsed amount, date, merchant/payee, category hint, payment state, source reference, and confidence, but it is not trusted financial state and must not feed Safe to Spend until a later review flow converts a user-confirmed proposal into a trusted `Income`, `Bill`, or `Expense`.

Persistent email source references should store stable provider metadata and hashes instead of raw subjects or body content where practical. Transient parsing candidates may carry sender, subject, and snippet while a scan is running, but debug summaries and persisted source references should minimize sensitive content.

## Testing Strategy

- Unit tests for domain models, recurrence, paid/unpaid state, and Safe to Spend.
- Persistence round-trip tests for trusted records.
- Parser fixture tests for email ingestion and AI-assisted extraction.
- Review queue tests for confirm, edit, reject, merge, and duplicate behavior.
- Privacy boundary tests where practical, including logging redaction and proposed-versus-confirmed record separation.
- Launch readiness tests for privacy-safe analytics, crash reporting metadata, support diagnostics, TestFlight candidate gates, App Store privacy disclosure mapping, primary-device QA coverage, and post-launch monitoring contracts.
