# Phase 1 - Foundation

Manual budgeting MVP for the SwiftUI-first iOS app. This phase proves income, recurring bills, expenses, categories, paid/unpaid state, reminders, persistence, and Safe to Spend without email automation.

## Phase Status

Status: App integration in progress
Last Updated: 2026-05-09
Owner: AI/User

## Scope

Phase 1 includes local-first manual budgeting. It does not include Gmail, Outlook, AI extraction, bank aggregation, shared accounts, or backend-required workflows.

## Checklist

- [x] Define core financial models
  - Context: Income, bills, expenses, categories, budget periods, and paid/unpaid state need stable types before screens and persistence are built.
  - Done when: Swift models or equivalent domain types exist for income, bill, expense, category, budget period, and payment state, with tests or fixtures covering required fields.
  - Notes: Implemented `BudgetPalCore` domain models in `Sources/BudgetPalCore/FinanceModels.swift` for income, bills, expenses, categories, budget periods, recurrence, money, and paid/unpaid state. Covered required fields, validation, period boundaries, and Codable round-trip fixtures in `Tests/BudgetPalCoreTests/FinanceModelsTests.swift`; `swift test` passed on 2026-05-08.

- [x] Implement local persistence
  - Context: Phase 1 should work without accounts, backend sync, or email access.
  - Done when: User-created income, bills, expenses, categories, and paid/unpaid changes survive app restart in local storage.
  - Notes: Added a runnable `BudgetPalApp` executable target in `Package.swift` with file-backed local JSON persistence in `Sources/BudgetPalApp/BudgetPalStore.swift`. Income, bills, expenses, default categories, budget period, and paid/unpaid bill changes are saved to Application Support and reloaded on app start; `swift test` passed on 2026-05-08.

- [x] Build onboarding flow
  - Context: Users need to establish budget cadence and create an initial usable budget.
  - Done when: A first-run user can choose budget cadence, optionally add income and bills, and reach the dashboard without dead ends.
  - Notes: Implemented first-run onboarding in `Sources/BudgetPalApp/BudgetPalApp.swift` with cadence, currency, local-first privacy acknowledgement, and reminder permission timing. Persisted in `BudgetPalLocalState.onboarding` and covered by `BudgetPalAppTests`.

- [x] Build income setup screens
  - Context: Income is the starting point for Safe to Spend and period planning.
  - Done when: A user can create, edit, delete, and view one-time and recurring income records.
  - Notes: Users can create, view, edit, delete, and persist one-time or monthly recurring income records in `Sources/BudgetPalApp/BudgetPalApp.swift` and `Sources/BudgetPalApp/BudgetPalStore.swift`; app persistence coverage exists in `Tests/BudgetPalAppTests/BudgetPalStoreTests.swift`.

- [x] Build recurring bill setup screens
  - Context: Bills are the main obligations that reduce Safe to Spend.
  - Done when: A user can create, edit, delete, view, and mark recurring or one-time bills as paid or unpaid.
  - Notes: Users can create, view, edit, delete, categorize, configure reminders for, and mark bill occurrences paid/unpaid. Per-occurrence recurring bill state is persisted with `BillPaymentOverride` and covered by core/app tests.

- [x] Build manual expense entry screens
  - Context: Expenses reduce available money and validate the app's daily-use workflow before automation.
  - Done when: A user can create, edit, delete, categorize, and view manual expenses for the active budget period.
  - Notes: Users can create, view, edit, delete, categorize, and persist manual expenses in the app. Store round-trip and recalculation behavior are covered by `Tests/BudgetPalAppTests/BudgetPalStoreTests.swift`.

- [x] Build category management
  - Context: Categories support dashboard grouping, future parser mapping, and user review clarity.
  - Done when: Default categories exist and a user can assign categories to bills and expenses.
  - Notes: Default categories exist, bill and expense forms support category assignment, and the Records tab can add categories. Deletion exists in store code; a fuller edit/delete category UI can be refined later.

- [x] Implement Safe to Spend calculation
  - Context: Safe to Spend is the app's core promise and must be deterministic.
  - Done when: A tested calculation derives available spend from income, expenses, unpaid bills, paid bills, and budget period boundaries.
  - Notes: Implemented reusable `SafeToSpendCalculator`, `SafeToSpendResult`, and recurrence occurrence expansion in `Sources/BudgetPalCore/BudgetingCalculations.swift`. Phase 7 forecasts now call this shared calculator instead of duplicating calculation logic in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`. Covered by `Tests/BudgetPalCoreTests/BudgetingCalculationsTests.swift`; `swift test` passed on 2026-05-08 with 57 tests.

- [x] Build dashboard
  - Context: The dashboard is the main answer surface for current financial state.
  - Done when: The dashboard shows Safe to Spend, upcoming unpaid bills, period income, period expenses, and quick actions for income, bills, and expenses.
  - Notes: Dashboard now includes Safe to Spend, period income/expenses, unpaid/paid bills, upcoming unpaid bill occurrence actions, quick actions for income/bill/expense, and Phase 7 insight rows.

- [x] Add bill reminders
  - Context: Reminders help users avoid missed payments without requiring email or bank integrations.
  - Done when: Users can opt into local notifications for upcoming bills and reminders respect permission state.
  - Notes: Added persisted `ReminderPreference`, bill form reminder toggles, onboarding permission timing, and a local notification scheduler. Tests use an injected scheduler to verify persistence without hitting system notification APIs.

- [x] Add Phase 1 tests
  - Context: The MVP financial model needs regression protection before email and AI proposals are layered on.
  - Done when: Unit tests cover Safe to Spend, recurrence behavior, paid/unpaid state, persistence round-trips, and core model validation.
  - Notes: Core tests cover models, recurrence, Safe to Spend, paid/unpaid state, default categories, and per-occurrence bill overrides. `Tests/BudgetPalAppTests/BudgetPalStoreTests.swift` covers local persistence round trips for onboarding, records, payment overrides, reminders, review queue, AI settings, and cloud sync state.

- [ ] Document Phase 1 implementation decisions
  - Context: Future AI sessions need to know why the model and UX were shaped this way.
  - Done when: Material decisions from implementation are added to `docs/07-open-questions-and-decisions.md` or `docs/05-technical-architecture.md`.
  - Notes: Initial domain-layer package decision recorded in `docs/07-open-questions-and-decisions.md` on 2026-05-08.

## Risks / Dead Code Watch

- Risk: Email ingestion model assumptions leak into Phase 1 and make the manual app more complex than needed.
- Why it matters: Phase 1 should prove the budgeting model and UX before automation adds uncertainty.
- Mitigation: Keep all detected/proposed item concepts out of trusted financial state until Phase 2.

- Risk: Safe to Spend becomes a UI-only calculation.
- Why it matters: Future email parsing and tests need one deterministic domain calculation.
- Mitigation: Implement Safe to Spend in a reusable model/service with unit tests.

- Risk: Unused prototype screens accumulate during early SwiftUI iteration.
- Why it matters: Dead screens make future AI sessions choose stale patterns.
- Mitigation: Record abandoned screens here and remove unused navigation paths before marking related checklist items done.
