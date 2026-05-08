# Phase 1 - Foundation

Manual budgeting MVP for the SwiftUI-first iOS app. This phase proves income, recurring bills, expenses, categories, paid/unpaid state, reminders, persistence, and Safe to Spend without email automation.

## Phase Status

Status: In Progress
Last Updated: 2026-05-08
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

- [ ] Build onboarding flow
  - Context: Users need to establish budget cadence and create an initial usable budget.
  - Done when: A first-run user can choose budget cadence, optionally add income and bills, and reach the dashboard without dead ends.
  - Notes:

- [ ] Build income setup screens
  - Context: Income is the starting point for Safe to Spend and period planning.
  - Done when: A user can create, edit, delete, and view one-time and recurring income records.
  - Notes: Partial runnable app support exists in `Sources/BudgetPalApp/BudgetPalApp.swift`: users can create, view, and delete one-time or monthly recurring income records. This remains unchecked until edit-in-place behavior exists.

- [ ] Build recurring bill setup screens
  - Context: Bills are the main obligations that reduce Safe to Spend.
  - Done when: A user can create, edit, delete, view, and mark recurring or one-time bills as paid or unpaid.
  - Notes: Partial runnable app support exists in `Sources/BudgetPalApp/BudgetPalApp.swift`: users can create, view, delete, and toggle paid/unpaid state for one-time or monthly recurring bills. This remains unchecked until edit-in-place behavior exists.

- [ ] Build manual expense entry screens
  - Context: Expenses reduce available money and validate the app's daily-use workflow before automation.
  - Done when: A user can create, edit, delete, categorize, and view manual expenses for the active budget period.
  - Notes: Partial runnable app support exists in `Sources/BudgetPalApp/BudgetPalApp.swift`: users can create, view, delete, and categorize expenses against default expense categories. This remains unchecked until edit-in-place behavior exists.

- [ ] Build category management
  - Context: Categories support dashboard grouping, future parser mapping, and user review clarity.
  - Done when: Default categories exist and a user can assign categories to bills and expenses.
  - Notes: Partial core support exists in `DefaultBudgetCategories` in `Sources/BudgetPalCore/BudgetingCalculations.swift`, and app expense forms allow category assignment. This remains unchecked until bill category assignment and category management behavior are complete.

- [x] Implement Safe to Spend calculation
  - Context: Safe to Spend is the app's core promise and must be deterministic.
  - Done when: A tested calculation derives available spend from income, expenses, unpaid bills, paid bills, and budget period boundaries.
  - Notes: Implemented reusable `SafeToSpendCalculator`, `SafeToSpendResult`, and recurrence occurrence expansion in `Sources/BudgetPalCore/BudgetingCalculations.swift`. Phase 7 forecasts now call this shared calculator instead of duplicating calculation logic in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`. Covered by `Tests/BudgetPalCoreTests/BudgetingCalculationsTests.swift`; `swift test` passed on 2026-05-08 with 57 tests.

- [ ] Build dashboard
  - Context: The dashboard is the main answer surface for current financial state.
  - Done when: The dashboard shows Safe to Spend, upcoming unpaid bills, period income, period expenses, and quick actions for income, bills, and expenses.
  - Notes: Partial runnable dashboard exists in `Sources/BudgetPalApp/BudgetPalApp.swift`, showing Safe to Spend, period income, period expenses, unpaid bills, paid bills, and upcoming unpaid bills. This remains unchecked until dashboard quick actions and onboarding path are complete.

- [ ] Add bill reminders
  - Context: Reminders help users avoid missed payments without requiring email or bank integrations.
  - Done when: Users can opt into local notifications for upcoming bills and reminders respect permission state.
  - Notes:

- [ ] Add Phase 1 tests
  - Context: The MVP financial model needs regression protection before email and AI proposals are layered on.
  - Done when: Unit tests cover Safe to Spend, recurrence behavior, paid/unpaid state, persistence round-trips, and core model validation.
  - Notes: Partial test coverage exists in `Tests/BudgetPalCoreTests/FinanceModelsTests.swift` and `Tests/BudgetPalCoreTests/BudgetingCalculationsTests.swift` for core validation, Safe to Spend, paid/unpaid state, recurrence expansion, default categories, and forecast double-count protection. This remains unchecked until local persistence round-trip tests exist.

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
