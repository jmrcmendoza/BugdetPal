# Phase 4 - Beta And Launch

Beta readiness, TestFlight, privacy disclosures, analytics, crash reporting, support flows, launch criteria, and post-launch monitoring for `BudgetPal: Bills & Money`.

## Phase Status

Status: Core launch-readiness contracts in progress
Last Updated: 2026-05-08
Owner: AI/User

## Scope

Phase 4 prepares the iOS app for external testing and App Store launch after the core manual budgeting flow and approved ingestion/parsing scope are stable.

## Checklist

- [ ] Define beta readiness criteria
  - Context: TestFlight should start only when core workflows are stable enough for external users.
  - Done when: A written beta gate lists required passing workflows, known acceptable limitations, blocked launch issues, and owner sign-off.
  - Notes: Partial core implementation exists in `Sources/BudgetPalCore/LaunchReadinessModels.swift`, with iPhone 12 Pro as the primary launch QA device and external beta validation requiring all required checks to be complete and covered on that device. Covered by `Tests/BudgetPalCoreTests/LaunchReadinessModelsTests.swift`. This remains unchecked until the full written beta gate, limitations, blockers, and owner sign-off are finalized.

- [ ] Prepare TestFlight build process
  - Context: Repeatable beta distribution reduces release mistakes.
  - Done when: Build, signing, versioning, release notes, and TestFlight upload steps are documented and successfully exercised.
  - Notes: Partial core candidate validation exists in `Sources/BudgetPalCore/LaunchTestFlightModels.swift`, covering version, build number, privacy-safe release note label, and beta gate validation. `BudgetPal.xcodeproj` now provides iOS Simulator-runnable app and core framework targets for manual testing, but this remains unchecked until signing, archive/upload process, and exercised TestFlight build exist.

- [ ] Complete App Store privacy nutrition labels
  - Context: Budgeting and email-derived data require accurate App Store privacy disclosure.
  - Done when: Data collection, linked data, tracking, diagnostics, email data use, and deletion behavior are mapped to Apple's privacy questionnaire.
  - Notes: Partial code mapping exists in `Sources/BudgetPalCore/LaunchAppStorePrivacyModels.swift`, deriving disclosures from enabled launch features for financial info, email user content, contact info, identifiers, usage data, diagnostics, and tracking=false. Covered by `Tests/BudgetPalCoreTests/LaunchAppStorePrivacyModelsTests.swift`. This remains unchecked until actual enabled app behavior and App Store metadata are finalized.

- [ ] Add analytics plan
  - Context: The team needs product health signals without compromising privacy.
  - Done when: Analytics events are documented, minimized, implemented where approved, and exclude raw financial or email content.
  - Notes: Partial implementation exists in `Sources/BudgetPalCore/LaunchPrivacyModels.swift` and `Sources/BudgetPalCore/LaunchAnalyticsModels.swift`. Analytics can be emitted only through `LaunchSignalAnalyticsAdapter`, which accepts `.analyticsEvent` signals and privacy-safe allowlisted fields. Tests in `Tests/BudgetPalCoreTests/LaunchPrivacyModelsTests.swift` and `Tests/BudgetPalCoreTests/LaunchAnalyticsModelsTests.swift` verify rejection of raw amounts, balances, merchant/payee labels, raw email terms, tokens, parser/AI payloads, support text, and unsupported signal kinds. This remains unchecked until an analytics provider is selected, configured, and verified in the app.

- [ ] Add crash reporting
  - Context: Beta and launch need visibility into app stability.
  - Done when: Crash reporting is integrated, symbolication works, and reports avoid sensitive financial or email payloads.
  - Notes: Partial implementation exists in `Sources/BudgetPalCore/LaunchCrashReportingModels.swift`. Crash breadcrumbs and custom keys can be emitted only from privacy-reviewed `LaunchSignal` values. Covered by `Tests/BudgetPalCoreTests/LaunchCrashReportingModelsTests.swift`. This remains unchecked until a crash provider is integrated, symbolication is verified, and app-level crash QA exists.

- [ ] Build support flow
  - Context: Users need a way to get help, report issues, and request deletion or disconnect guidance.
  - Done when: In-app support entry points, support contact, troubleshooting copy, and privacy/data deletion guidance are available.
  - Notes: Partial support diagnostics and deletion/disconnect guidance are implemented in `Sources/BudgetPalCore/LaunchSupportModels.swift`, with privacy-safe diagnostic labels and a reminder not to include balances, bill names, merchant names, account numbers, raw email text, tokens, or sensitive screenshots. Covered by `Tests/BudgetPalCoreTests/LaunchSupportModelsTests.swift`. This remains unchecked until an in-app support entry point and support contact exist.

- [ ] Verify privacy and security review
  - Context: Budget and email integrations create user trust risk.
  - Done when: Token handling, local storage, backend storage, AI parsing, deletion, logging, analytics, and crash reporting are reviewed against documented privacy boundaries.
  - Notes: Partial executable privacy boundaries now exist for launch diagnostics in `Sources/BudgetPalCore/LaunchPrivacyModels.swift`, analytics in `LaunchAnalyticsModels.swift`, crash reporting in `LaunchCrashReportingModels.swift`, and support diagnostics in `LaunchSupportModels.swift`. This remains unchecked until app-level token handling, storage, deletion, logging, SDK configuration, and enabled provider/AI paths are reviewed.

- [ ] Complete accessibility pass
  - Context: The app should be usable across common iOS accessibility settings.
  - Done when: Dynamic Type, VoiceOver labels, color contrast, hit targets, and important dashboard states are tested and fixed.
  - Notes: iPhone 12 Pro is the primary QA device in `Sources/BudgetPalCore/LaunchReadinessModels.swift`. This remains unchecked until an iOS UI exists and accessibility is tested.

- [ ] Complete launch QA
  - Context: Launch requires confidence in core money workflows.
  - Done when: Manual QA covers onboarding, income, bills, expenses, paid/unpaid changes, Safe to Spend, review queue if included, offline behavior, upgrade behavior, and error states.
  - Notes: Core launch readiness checks can now model required QA completion and iPhone 12 Pro coverage in `Sources/BudgetPalCore/LaunchReadinessModels.swift`. This remains unchecked until QA is executed against an app build.

- [ ] Define launch criteria
  - Context: The team needs an explicit decision point for release.
  - Done when: Launch criteria list required metrics, required tests, unresolved acceptable issues, App Store metadata readiness, privacy readiness, and owner approval.
  - Notes:

- [ ] Set up post-launch monitoring
  - Context: Early launch issues should be detected quickly.
  - Done when: A monitoring checklist exists for crashes, support volume, onboarding drop-off, data deletion issues, ingestion failures if enabled, and App Store review feedback.
  - Notes: Partial monitoring model exists in `Sources/BudgetPalCore/LaunchMonitoringModels.swift`, covering crash-free sessions, support volume, onboarding completion, first-record creation, deletion requests, Safe to Spend defects, App Store review themes, optional Gmail failures, and escalation reasons for data loss, sensitive data leaks, crash spikes, incorrect Safe to Spend, and privacy mismatch. Covered by `Tests/BudgetPalCoreTests/LaunchMonitoringModelsTests.swift`. This remains unchecked until monitoring owners, dashboards, and cadence exist.

## Risks / Dead Code Watch

- Risk: Analytics or crash logs include sensitive financial or email-derived content.
- Why it matters: This would violate the privacy-first product promise.
- Mitigation: Review event schemas and crash metadata before beta and launch.

- Risk: Launch scope expands to include unfinished provider or AI behavior.
- Why it matters: Users may encounter unreliable automation in a money-management app.
- Mitigation: Keep launch criteria explicit and ship incomplete integrations only behind clear beta flags or not at all.

- Risk: Beta workarounds become permanent release behavior.
- Why it matters: Temporary support, logging, or feature flags can become undocumented production risk.
- Mitigation: Track beta-only code and remove or document it before launch sign-off.
