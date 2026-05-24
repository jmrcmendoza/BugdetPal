# Open Questions And Decisions

This file records decisions, unresolved questions, assumptions, and integration choices that may need revisiting. Move deleted or replaced checklist items here with a reason instead of losing context.

## Decision Log

### 2026-05-07 - BudgetPal starts iOS-first

Decision: BudgetPal starts as a native iOS app, not Android or web.

Reason: The initial product should focus on one high-quality mobile budgeting workflow before expanding platform scope.

Impact: Architecture and planning assume SwiftUI-first iOS implementation.

### 2026-05-07 - Phase 1 is manual budgeting only

Decision: Phase 1 avoids email automation, AI parsing, and backend-required workflows.

Reason: The financial model, UX, persistence, and Safe to Spend calculation should be proven before adding ingestion complexity.

Impact: Gmail, Outlook, and AI parsing are deferred to later phases.

### 2026-05-07 - Gmail is the first ingestion provider

Decision: Gmail OAuth is the first automated email ingestion provider.

Reason: Gmail offers a clear provider API path for consented email scanning.

Impact: Outlook support is planned later after provider abstractions and review workflows are proven.

### 2026-05-07 - AI is assistive, not authoritative

Decision: AI may assist with parsing and rule suggestions, but it is not the accounting source of truth.

Reason: Budget data must be explainable, reviewable, and user-confirmed.

Impact: AI output creates proposals only and must pass review before affecting Safe to Spend.

### 2026-05-07 - Markdown docs are planning source of truth

Decision: Planning, phase state, risks, and AI working context live in Markdown under `docs/`.

Reason: Future AI sessions need durable context that can be read without relying on prior chat history.

Impact: AI agents should update these docs alongside implementation changes.

### 2026-05-08 - Core budgeting models start in a Swift package

Decision: Phase 1 core financial models live in the `BudgetPalCore` Swift package before the SwiftUI app shell is introduced.

Reason: The manual budgeting domain can be tested independently while the app scaffold, persistence framework, and minimum iOS version remain open.

Impact: Income, bills, expenses, categories, budget periods, recurrence, money, and paid/unpaid state are available as reusable domain types for the future SwiftUI presentation and local persistence layers.

### 2026-05-08 - Phase 2 email ingestion starts with untrusted core contracts

Decision: Phase 2 begins by adding Gmail-first ingestion contracts to `BudgetPalCore`: OAuth scope policy, connection/failure states, user sync boundaries, transient finance-email candidates, minimized source references, untrusted proposed financial records, parser confidence, review states, duplicate keys, and redacted debug summaries.

Reason: Provider boundaries and proposed-record types need to exist before OAuth UI or live Gmail scanning so email-derived data cannot accidentally become trusted financial state.

Impact: Gmail-specific implementation can plug into shared ingestion types later. `ProposedFinancialRecord` remains untrusted and must not feed Safe to Spend until the user confirms it through a future review flow.

### 2026-05-08 - Initial Gmail OAuth scopes are read-only

Decision: The first Gmail integration contract uses `profile`, `email`, and `https://www.googleapis.com/auth/gmail.readonly`.

Reason: BudgetPal needs user identity context plus enough read-only Gmail access to respect user-selected queries and parse finance messages. Metadata-only Gmail access is deferred because it may not support the targeted query and parsing flow well enough for the first implementation.

Impact: BudgetPal must provide clear consent copy, user-controlled scan boundaries, secure token storage, disconnect behavior, and data minimization before the OAuth checklist can be marked complete. The app must not mutate Gmail messages.

### 2026-05-08 - Phase 3 AI parsing is blocked until Phase 2 review foundations exist

Decision: Do not implement Phase 3 AI parsing, confidence treatment, pattern learning, or rule-creation behavior until Phase 2 has a working deterministic parser pipeline, user review queue, duplicate detection, privacy handling, and regression fixtures.

Reason: `ProposedFinancialRecord` and related core contracts exist, but Phase 2 still lacks the stable parser and review workflow required to ensure AI output remains only a reviewable proposal and never affects Safe to Spend directly.

Impact: Phase 3 documentation may describe the boundary, but implementation should pause at the dependency check. AI prompts, provider calls, learned-rule formats, and messy-email fixtures should be added only after Phase 2 can prove proposed records stay untrusted until user confirmation.

### 2026-05-08 - Phase 2 core parser and review blocker is resolved

Decision: Phase 3 core AI-boundary implementation may proceed against `BudgetPalCore` now that deterministic parsing, review queue actions, duplicate-aware enqueueing, confidence reasons, review attention flags, and messy-email fixtures exist.

Reason: `Sources/BudgetPalCore/EmailParsingAndReview.swift` adds the missing core parser/review foundation, and `Tests/BudgetPalCoreTests/EmailParsingAndReviewTests.swift` plus `Tests/BudgetPalCoreTests/Fixtures/messy-email-fixtures.json` verify parser fixtures, low-confidence treatment, duplicate flagging, privacy redaction, and confirm/reject/defer/merge review actions.

Impact: AI output must still become proposed records only and pass through deterministic validation and review. Live Gmail OAuth, discovery, persistence, and review UI remain Phase 2 product work and should not be assumed by Phase 3 core code.

### 2026-05-08 - Phase 4 launch services start as provider-neutral core contracts

Decision: Analytics, crash reporting, support diagnostics, TestFlight readiness, App Store privacy disclosure mapping, beta readiness, and post-launch monitoring start as provider-neutral contracts in `BudgetPalCore`.

Reason: The repository does not yet contain an iOS app target or third-party SDK setup. Provider-neutral contracts let launch-sensitive data flows be tested before SDKs, TestFlight, App Store Connect, or UI wiring are introduced.

Impact: Analytics and crash reporting must flow through privacy-reviewed `LaunchSignal` adapters. Support diagnostics must use privacy-safe labels and avoid raw support message text. iPhone 12 Pro is the primary launch QA device. Provider choices, SDK configuration, symbolication, App Store metadata, and actual QA remain open until the app target exists.

### 2026-05-08 - Phase 6 recommends iCloud private database sync before a custom backend

Decision: Phase 6 should use iCloud/CloudKit private database sync and encrypted device-local storage for basic budgeting backup and multi-device recovery. A custom BudgetPal backend is deferred and should not be required for basic budgeting.

Reason: BudgetPal is local-first and privacy-first. The current trusted data model can sync user-created or user-confirmed structured records without giving BudgetPal a server-side copy of the user's financial state. A custom backend would add account, deletion, breach, operations, and privacy obligations before the product needs them.

Impact: Trusted records such as income, bills, expenses, categories, budget periods, paid/unpaid state, and reminder preferences are syncable. Proposed records, parser candidates, AI-assisted proposals, raw Gmail content, raw AI payloads, OAuth tokens, Safe to Spend snapshots, and privacy-sensitive diagnostics remain local-only unless a later explicit product decision adds consented, minimized sync. Safe to Spend remains derived from trusted records only.

### 2026-05-08 - Phase 6 restore prefers trusted records and reviewable conflicts

Decision: Backup restore should rebuild BudgetPal from synced trusted records and local secure settings. When cloud and local trusted records conflict, the app should keep the user's local data usable offline, apply deterministic field-level or latest-confirmed merges where safe, and surface unresolved duplicates for review instead of silently overwriting financial state.

Reason: Local-first budgeting must keep working offline and should not allow remote sync events, parser output, or AI proposals to silently change the trusted accounting view.

Impact: Phase 6 needs sync metadata, tombstones, recovery statuses, deletion/export flows, and tests for trusted-record sync policy, local-only proposal policy, conflict handling, migration from local-only data, offline queueing, and restore boundaries.

### 2026-05-08 - Phase 7 starts with deterministic explainable insights

Decision: Advanced budgeting intelligence starts with deterministic core insight contracts before AI narrative summaries or app-level automation.

Reason: BudgetPal's insights must be explainable from trusted records and Safe to Spend must remain deterministic, testable, and separate from parser candidates, AI proposals, raw Gmail content, and cached snapshots.

Impact: `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift` defines insight types, settings, detail payloads, Safe to Spend forecasts, privacy-safe reminder suggestions, and AI boundary policy. Category budget suggestions, recurring-charge insights, and notification suggestions are proposals only and do not create or mutate financial state.

### 2026-05-08 - Phase 7 AI summaries are deferred behind deterministic insight stability

Decision: AI may later summarize or explain deterministic insights, but AI must not generate authoritative insight eligibility, treat untrusted proposals as fact, change financial records, schedule reminders, or provide tax, credit, investment, legal, or professional financial advice.

Reason: The product promise is clarity from trusted records, not automated advice or hidden financial state changes.

Impact: `AdvancedBudgetingAIBoundaryPolicy` forbids authoritative financial changes and untrusted-proposal-as-fact behavior. Future AI prompt work must be opt-in, minimized, documented, and covered by tests before any checklist item is marked complete.

### 2026-05-08 - Phase 1 gets a runnable SwiftUI shell and shared Safe to Spend service

Decision: Add a small SwiftUI executable target, `BudgetPalApp`, with file-backed JSON persistence for local manual testing, and move Safe to Spend plus recurrence expansion into reusable `BudgetPalCore` services.

Reason: The project had strong core contracts but no runnable app surface, and Phase 7 forecasts were carrying duplicated Safe to Spend logic. Manual app testing needs an actual dashboard and local record entry path, while all future surfaces need one deterministic calculator.

Impact: `Package.swift` now exposes `BudgetPalApp`; `Sources/BudgetPalApp/BudgetPalApp.swift` and `BudgetPalStore.swift` provide a local dashboard, income/bill/expense entry, paid-state toggling, deletes, default categories, and Application Support persistence. `Sources/BudgetPalCore/BudgetingCalculations.swift` defines `SafeToSpendCalculator`, recurrence occurrence expansion, and default categories. Phase 7 forecast generation calls the shared calculator. Edit-in-place, onboarding, reminders, full category management, signing, and TestFlight/archive setup remain future work.

### 2026-05-08 - Add Xcode project for iOS Simulator testing

Decision: Add `BudgetPal.xcodeproj` with a `BudgetPal` iOS app target and `BudgetPalCore` framework target that reuse the existing Swift source files.

Reason: Opening the Swift package in Xcode exposed package schemes, but Xcode reported no supported run platform for the package executable, so the iOS Simulator could not launch the app.

Impact: Developers should open `BudgetPal.xcodeproj` for Simulator testing, select the `BudgetPal` scheme, choose an iPhone Simulator such as `Velora iPhone 12 Pro`, and Run. Command-line verification succeeded with `xcodebuild -project BudgetPal.xcodeproj -scheme BudgetPal -destination 'platform=iOS Simulator,name=Velora iPhone 12 Pro' build`, followed by `simctl install` and `simctl launch`.

### 2026-05-12 - Production AI parsing uses a server-side boundary

Decision: BudgetPal's production OpenAI parsing endpoint uses server-side functions, with the iOS app calling a deployed endpoint instead of embedding OpenAI credentials.

Reason: The OpenAI API key must remain server-side, while the app still needs a stable endpoint for consented AI-assisted parsing.

Impact: This was originally implemented with Vercel serverless functions, then superseded by the 2026-05-23 Supabase Edge Function decision below.

### 2026-05-23 - Production AI endpoints use Supabase Edge Functions

Decision: BudgetPal's production AI assistance, watched-merchant AI email fallback, AI beta feature flags, and shared parser pattern endpoints use Supabase Edge Functions under `https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/...`.

Reason: BudgetPal already uses Supabase for account profile sync and account deletion. Keeping OpenAI calls in Supabase removes the need for a separate Vercel deployment while preserving a server-side secret boundary.

Impact: Debug builds still default to the local Node endpoint at `http://127.0.0.1:8787`; release builds default to Supabase Edge Function URLs. Supabase must be configured with `OPENAI_API_KEY`, `OPENAI_DEFAULT_MODEL`, `OPENAI_FALLBACK_MODEL`, `AI_BETA_WHITELIST_JSON`, and `APPROVED_PATTERNS_JSON` before production AI is enabled. AI beta access can be granted by verified Apple user ID or by hashed verified Supabase Profile email.

## Open Questions

- What is the first budget cadence?
  - Needed by: Onboarding and Safe to Spend.
  - Options: monthly only, pay-cycle based, or both.
  - Resolve when: Phase 1 onboarding is designed.

- What minimum iOS version should BudgetPal support?
  - Needed by: SwiftUI APIs, persistence choice, notification behavior, and App Store planning.
  - Options: latest major iOS only, current plus previous major, or broader compatibility.
  - Resolve when: app scaffold and dependency choices are made.

- What exact formula should Safe to Spend use for unpaid bills due after the current budget period?
  - Needed by: domain model and tests.
  - Options: current period only, rolling horizon, or user-configurable reserve window.
  - Resolve when: Phase 1 calculation tests are written.

- Which Phase 7 insight thresholds should be exposed to users?
  - Needed by: Insight settings UI.
  - Options: simple on/off controls only, advanced per-insight thresholds, or preset sensitivity levels.
  - Resolve when: Dashboard or insight settings UI is designed.

## Resolved Assumptions

- BudgetPal starts as an iOS-first product.
- The default implementation assumption is SwiftUI-first.
- The product uses a privacy-first hybrid data approach.
- Phase 1 is manual-first and does not require email automation.
- Gmail OAuth comes before Outlook.
- AI assists parsing and rule suggestions but does not own accounting truth.
- User-confirmed structured records are the trusted financial state.
- Markdown under `docs/` is durable AI context.
- The first Gmail scope set is `profile`, `email`, and `https://www.googleapis.com/auth/gmail.readonly`, subject to OAuth implementation and privacy review before launch.
- Basic budgeting backup should use iCloud/CloudKit private database sync first, with no custom backend dependency.
- Advanced budgeting intelligence should derive facts from trusted records and label budget/reminder/recurring-charge suggestions as proposals.
- The initial Phase 1 local testing shell uses file-backed JSON persistence before a production iOS persistence framework is selected.
- AI parsing runs through a backend service boundary, now implemented with Supabase Edge Functions for production.

## Integration Decisions To Revisit Later

- Gmail OAuth scopes after live OAuth implementation and privacy review.
- Outlook provider abstraction after Gmail ingestion stabilizes.
- Backend need after iCloud backup/sync proves insufficient for explicitly documented non-basic-budgeting features.
- Analytics provider before beta.
- Crash reporting provider before beta.
- AI model/provider and redaction approach before Phase 3.
- Data deletion and export requirements before beta and App Store submission.
- Analytics provider and SDK configuration before external beta.
- Crash reporting provider, symbol upload process, and SDK configuration before external beta.
- Support contact, support destination, and in-app support entry point before external beta.
- Cross-device review queue sync after Gmail privacy handling, retention, and explicit consent are implemented.
- AI narrative insight summaries after deterministic insights have UI usage, consent, minimization, and regression tests.
- Production persistence framework choice before TestFlight if file-backed JSON is not sufficient.

## Moved Or Removed Checklist Items

- Moved 2026-05-08: "Should Phase 1 include cloud backup?" was resolved by the Phase 6 iCloud-first decision above. Cloud backup is no longer a Phase 1 requirement and should be tracked in `docs/08-phase-6-cloud-sync-and-backup.md`.
