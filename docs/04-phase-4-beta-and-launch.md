# Phase 4 - Beta And Launch

Beta readiness, TestFlight, privacy disclosures, analytics, crash reporting, support flows, launch criteria, and post-launch monitoring for `BudgetPal: Bills & Money`.

## Phase Status

Status: Not Started
Last Updated: 2026-05-07
Owner: AI/User

## Scope

Phase 4 prepares the iOS app for external testing and App Store launch after the core manual budgeting flow and approved ingestion/parsing scope are stable.

## Checklist

- [ ] Define beta readiness criteria
  - Context: TestFlight should start only when core workflows are stable enough for external users.
  - Done when: A written beta gate lists required passing workflows, known acceptable limitations, blocked launch issues, and owner sign-off.
  - Notes:

- [ ] Prepare TestFlight build process
  - Context: Repeatable beta distribution reduces release mistakes.
  - Done when: Build, signing, versioning, release notes, and TestFlight upload steps are documented and successfully exercised.
  - Notes:

- [ ] Complete App Store privacy nutrition labels
  - Context: Budgeting and email-derived data require accurate App Store privacy disclosure.
  - Done when: Data collection, linked data, tracking, diagnostics, email data use, and deletion behavior are mapped to Apple's privacy questionnaire.
  - Notes:

- [ ] Add analytics plan
  - Context: The team needs product health signals without compromising privacy.
  - Done when: Analytics events are documented, minimized, implemented where approved, and exclude raw financial or email content.
  - Notes:

- [ ] Add crash reporting
  - Context: Beta and launch need visibility into app stability.
  - Done when: Crash reporting is integrated, symbolication works, and reports avoid sensitive financial or email payloads.
  - Notes:

- [ ] Build support flow
  - Context: Users need a way to get help, report issues, and request deletion or disconnect guidance.
  - Done when: In-app support entry points, support contact, troubleshooting copy, and privacy/data deletion guidance are available.
  - Notes:

- [ ] Verify privacy and security review
  - Context: Budget and email integrations create user trust risk.
  - Done when: Token handling, local storage, backend storage, AI parsing, deletion, logging, analytics, and crash reporting are reviewed against documented privacy boundaries.
  - Notes:

- [ ] Complete accessibility pass
  - Context: The app should be usable across common iOS accessibility settings.
  - Done when: Dynamic Type, VoiceOver labels, color contrast, hit targets, and important dashboard states are tested and fixed.
  - Notes:

- [ ] Complete launch QA
  - Context: Launch requires confidence in core money workflows.
  - Done when: Manual QA covers onboarding, income, bills, expenses, paid/unpaid changes, Safe to Spend, review queue if included, offline behavior, upgrade behavior, and error states.
  - Notes:

- [ ] Define launch criteria
  - Context: The team needs an explicit decision point for release.
  - Done when: Launch criteria list required metrics, required tests, unresolved acceptable issues, App Store metadata readiness, privacy readiness, and owner approval.
  - Notes:

- [ ] Set up post-launch monitoring
  - Context: Early launch issues should be detected quickly.
  - Done when: A monitoring checklist exists for crashes, support volume, onboarding drop-off, data deletion issues, ingestion failures if enabled, and App Store review feedback.
  - Notes:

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
