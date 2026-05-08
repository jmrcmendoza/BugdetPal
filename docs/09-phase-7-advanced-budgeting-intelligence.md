# Phase 7 - Advanced Budgeting Intelligence

Deterministic, explainable budgeting insights that make BudgetPal's core promise clearer without turning the app into financial advice.

## Phase Status

Status: Core and app insight surfaces in progress
Last Updated: 2026-05-09
Owner: AI/User

## Scope

Phase 7 adds insight generation for spending trends, bill increases, upcoming cash crunches, category-level budget suggestions, subscription and recurring charge patterns, Safe to Spend forecasts, unusual spending, user-controlled insight settings, explainable insight details, and privacy-safe notification or reminder suggestions.

Insights must be derived from trusted records unless clearly labeled as proposals. Trusted records are user-created or user-confirmed structured records. Gmail remains the only email provider currently in scope; Outlook and other providers remain deferred. AI may summarize or explain stable deterministic insights later, but must not automatically change income, bills, expenses, categories, paid/unpaid state, Safe to Spend, reminders, or budgets.

## Current Core Implementation

Phase 7 now exists as `BudgetPalCore` contracts and tests plus a SwiftUI dashboard insight surface, detail screen, persisted settings state, and reminder suggestion approval/dismissal flow. AI narrative summaries remain deferred.

- `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift` defines insight types, settings, explainable detail payloads, privacy-safe notification suggestions, Safe to Spend forecast contracts, and the AI boundary policy.
- `AdvancedBudgetingInsightGenerator` creates deterministic insights from trusted `Income`, `Bill`, `Expense`, `BudgetCategory`, and `BudgetPeriod` arrays.
- `AdvancedBudgetingInsightGenerator` uses the shared Phase 1 `SafeToSpendCalculator` so forecasts do not duplicate or double-count core Safe to Spend math.
- `Tests/BudgetPalCoreTests/AdvancedBudgetingInsightsTests.swift` verifies trusted-record generation, settings opt-outs, Safe to Spend forecast behavior, proposal labeling, explainable sources, and AI boundary constraints. `Tests/BudgetPalCoreTests/BudgetingCalculationsTests.swift` covers the shared calculator and forecast double-count protection.

## Checklist

- [x] Define insight types and eligibility rules
  - Context: Phase 7 needs a stable taxonomy before UI, notifications, or AI summaries.
  - Done when: Core types define spending trends, bill increases, cash-crunch warnings, category suggestions, recurring-charge insights, Safe to Spend forecasts, unusual spending, notification suggestions, and settings gates.
  - Notes: Implemented `BudgetInsightType`, `BudgetInsightSettings`, `BudgetInsightGenerationContext`, and deterministic eligibility paths in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`.

- [x] Add deterministic insight generator
  - Context: Insights must be derived from trusted records and must not alter financial state.
  - Done when: A tested generator derives insights from trusted income, bills, expenses, categories, and budget periods only.
  - Notes: Implemented `AdvancedBudgetingInsightGenerator.generateInsights(...)` in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`; tests use trusted fixtures in `Tests/BudgetPalCoreTests/AdvancedBudgetingInsightsTests.swift`.

- [x] Add Safe to Spend forecast contracts
  - Context: Safe to Spend must remain deterministic and testable while future UI can show a forecast.
  - Done when: Forecast output exposes inputs and projected values without storing derived snapshots as financial truth.
  - Notes: Implemented `SafeToSpendForecast` and `makeSafeToSpendForecast(...)` in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`; it now delegates core period math to `SafeToSpendCalculator` in `Sources/BudgetPalCore/BudgetingCalculations.swift`. Covered by `testSafeToSpendForecastUsesTrustedStructuredRecordsOnly` and `testForecastDoesNotDoubleCountFutureIncome`.

- [x] Add explainable insight detail model
  - Context: Every insight should be explainable from records users can inspect.
  - Done when: Insight details include explanation text, calculation inputs, source records, proposal labeling, and a state-change flag.
  - Notes: Implemented `BudgetInsightDetail` and `BudgetInsightSource` in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`; tests assert source records exist and no insight changes financial state.

- [x] Add user-controlled insight settings
  - Context: Users should be able to disable insight classes and reminder suggestions.
  - Done when: Core settings gate insight types and notification suggestions.
  - Notes: Implemented `BudgetInsightSettings`; `testUserSettingsDisableInsightTypesAndNotificationSuggestions` verifies disabled notification suggestions stay off.

- [x] Add privacy-safe notification suggestion model
  - Context: BudgetPal may suggest reminders but must not schedule or manipulate notifications without user action.
  - Done when: Notification suggestions are generated only from trusted unpaid bills and are marked as proposals.
  - Notes: Implemented `.notificationSuggestion` insight generation in `Sources/BudgetPalCore/AdvancedBudgetingInsights.swift`; proposal labeling covered by `testCategoryAndRecurringInsightsAreLabeledAsProposals`.

- [x] Add AI summary boundary policy
  - Context: AI narrative summaries should come only after deterministic insights are stable and must not become authoritative financial state.
  - Done when: Core policy records that AI cannot change financial state, cannot treat untrusted proposals as fact, and must avoid professional advice areas.
  - Notes: Implemented `AdvancedBudgetingAIBoundaryPolicy`; covered by `testAIBoundaryPolicyForbidsAuthoritativeFinancialChanges`.

- [x] Add Phase 7 tests
  - Context: Insight generation, Safe to Spend forecasts, privacy boundaries, and UI-ready states need regression protection.
  - Done when: Unit tests cover deterministic insight generation, settings, proposal labeling, explainability, Safe to Spend forecasts, and AI boundaries.
  - Notes: Added `Tests/BudgetPalCoreTests/AdvancedBudgetingInsightsTests.swift`; `swift test` passed on 2026-05-08 with 57 tests after the shared Safe to Spend calculator was added.

- [x] Build dashboard or insights surface
  - Context: Users need an app surface for scanning and opening insights.
  - Done when: SwiftUI shows insight cards or rows, empty states, disabled states, and calm non-alarmist language.
  - Notes: Dashboard now shows deterministic insight rows and an empty state when there are not enough trusted records.

- [x] Build insight detail screens
  - Context: Users must be able to inspect records and calculations behind each insight.
  - Done when: Tapping an insight opens a detail screen using `BudgetInsightDetail`, source records, and calculation inputs.
  - Notes: Added `InsightDetailView` using `BudgetInsightDetail` calculation inputs and source records.

- [x] Persist insight settings
  - Context: User control should survive app restart and sync boundaries need a clear decision.
  - Done when: Enabled insight types, thresholds where exposed, and notification suggestion preferences persist locally.
  - Notes: `BudgetPalLocalState` now persists `BudgetInsightSettings` with local JSON state and app-level persistence tests.

- [ ] Add AI-generated narrative summaries
  - Context: AI may help explain stable deterministic insights in plain language.
  - Done when: AI summaries are opt-in, generated from minimized deterministic insight payloads, clearly non-authoritative, and never update financial state.
  - Notes: Deferred until deterministic insights have UI usage and privacy review.

- [x] Implement reminder scheduling flow
  - Context: Notification suggestions are not reminders until the user opts in.
  - Done when: Users can approve, edit, or dismiss suggested reminders, and local notifications respect permission state.
  - Notes: Notification suggestion insights can be approved or dismissed from detail screens. Approval creates a persisted reminder preference; local notification scheduling still respects the global reminder permission setting.

- [x] Document Phase 7 implementation decisions
  - Context: Future AI sessions need the exact insight and AI boundaries.
  - Done when: Architecture and decision docs describe trusted-record inputs, deterministic Safe to Spend forecasts, AI boundaries, and notification behavior.
  - Notes: Updated `docs/05-technical-architecture.md` and `docs/07-open-questions-and-decisions.md` on 2026-05-08.

## Risks / Dead Code Watch

- Risk: Insight suggestions are mistaken for financial advice.
- Why it matters: BudgetPal should clarify records and patterns, not provide tax, credit, investment, legal, or professional financial advice.
- Mitigation: Keep language calm and descriptive; use `AdvancedBudgetingAIBoundaryPolicy` and product copy to forbid professional advice areas.

- Risk: AI summaries become a parallel insight engine.
- Why it matters: Safe to Spend and insight eligibility must remain deterministic and testable.
- Mitigation: Generate AI narrative only from stable deterministic insights, and keep AI unable to change financial state.

- Risk: Category budget suggestions silently create budgets.
- Why it matters: Suggested targets are proposals and may be wrong without user context.
- Mitigation: Keep category suggestions marked as `isProposal` and require explicit user action before any future budget target is saved.

- Risk: Notification suggestions become manipulative or shame-based.
- Why it matters: BudgetPal should feel calm and practical.
- Mitigation: Suggestions must be opt-in, dismissible, and based on trusted unpaid bills only.

- Dead Code Watch: Remove or document any future scoring model, model prompt, or ranking rule that is replaced by a newer insight engine.
