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

## Open Questions

- Which local persistence framework should Phase 1 use?
  - Needed by: Phase 1 implementation.
  - Options: SwiftData, Core Data, SQLite wrapper, or file-backed storage.
  - Resolve when: The app scaffold and minimum iOS deployment target are chosen.

- What is the first budget cadence?
  - Needed by: Onboarding and Safe to Spend.
  - Options: monthly only, pay-cycle based, or both.
  - Resolve when: Phase 1 onboarding is designed.

- What minimum iOS version should BudgetPal support?
  - Needed by: SwiftUI APIs, persistence choice, notification behavior, and App Store planning.
  - Options: latest major iOS only, current plus previous major, or broader compatibility.
  - Resolve when: app scaffold and dependency choices are made.

- Should Phase 1 include cloud backup?
  - Needed by: persistence and privacy architecture.
  - Options: no cloud backup, iCloud-only backup, or custom account-backed sync.
  - Resolve when: MVP reliability and privacy expectations are weighed.

- What exact formula should Safe to Spend use for unpaid bills due after the current budget period?
  - Needed by: domain model and tests.
  - Options: current period only, rolling horizon, or user-configurable reserve window.
  - Resolve when: Phase 1 calculation tests are written.

- Which Gmail scopes are acceptable for the first ingestion build?
  - Needed by: Phase 2 OAuth implementation and App Store privacy disclosures.
  - Options: metadata plus targeted reads if feasible, read-only Gmail scope, or narrower provider-specific query flow.
  - Resolve when: Gmail API proof of concept and privacy review are complete.

- Where should AI parsing run?
  - Needed by: Phase 3 architecture and privacy controls.
  - Options: device-side where possible, backend service boundary, or hybrid redaction service.
  - Resolve when: parser requirements, model choice, and data minimization strategy are known.

## Resolved Assumptions

- BudgetPal starts as an iOS-first product.
- The default implementation assumption is SwiftUI-first.
- The product uses a privacy-first hybrid data approach.
- Phase 1 is manual-first and does not require email automation.
- Gmail OAuth comes before Outlook.
- AI assists parsing and rule suggestions but does not own accounting truth.
- User-confirmed structured records are the trusted financial state.
- Markdown under `docs/` is durable AI context.

## Integration Decisions To Revisit Later

- Gmail OAuth scopes after prototype and privacy review.
- Outlook provider abstraction after Gmail ingestion stabilizes.
- Backend need after Phase 1 and before provider sync or AI parsing.
- Analytics provider before beta.
- Crash reporting provider before beta.
- AI model/provider and redaction approach before Phase 3.
- Data deletion and export requirements before beta and App Store submission.

## Moved Or Removed Checklist Items

No checklist items have been moved or removed yet.
