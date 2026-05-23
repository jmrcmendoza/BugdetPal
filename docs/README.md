# BudgetPal Planning Docs

BudgetPal is an iOS-first budgeting app for tracking income, bills, expenses, paid/unpaid state, and Safe to Spend. These Markdown files are the durable planning source of truth for product scope, technical direction, phase status, and future AI coding sessions.

## Current Phase

Current Phase: Multi-phase app integration for Phases 1, 2, 3, 4, 6, and 7

Source of truth rule: this section is the only place that should name the active phase. Phase documents may describe their own status, but future AI agents should update this pointer when the active implementation phase changes.

## Document Index

- [00-product-brief.md](00-product-brief.md): Vision, users, MVP boundaries, app flows, and App Store positioning.
- [01-phase-1-foundation.md](01-phase-1-foundation.md): Manual budgeting MVP with income, bills, expenses, categories, reminders, tests, and Safe to Spend.
- [02-phase-2-email-ingestion.md](02-phase-2-email-ingestion.md): Gmail-first OAuth ingestion, finance-email discovery, parsing pipeline, privacy, review queue, and failure states.
- [03-phase-3-ai-parsing-and-rules.md](03-phase-3-ai-parsing-and-rules.md): AI-assisted extraction, deterministic rule ownership, user-confirmed pattern learning, confidence, and regression fixtures.
- [04-phase-4-beta-and-launch.md](04-phase-4-beta-and-launch.md): Beta readiness, TestFlight, App Store privacy disclosures, analytics, crash reporting, support, launch, and monitoring.
- [05-technical-architecture.md](05-technical-architecture.md): SwiftUI-first iOS architecture, privacy-first hybrid data flow, persistence, backend responsibilities, Gmail OAuth, AI boundary, and platform constraints.
- [06-ai-working-context.md](06-ai-working-context.md): Operating rules for future AI agents, update discipline, dead-code handling, and before-final-answer checklist.
- [07-open-questions-and-decisions.md](07-open-questions-and-decisions.md): Decision log, open questions, resolved assumptions, and integration decisions to revisit.
- [08-phase-6-cloud-sync-and-backup.md](08-phase-6-cloud-sync-and-backup.md): BudgetPal profile sync for trusted records and watched merchants, backup/restore, conflict handling, deletion/export, encryption, migration, offline behavior, status UI, and privacy documentation.
- [09-phase-7-advanced-budgeting-intelligence.md](09-phase-7-advanced-budgeting-intelligence.md): Deterministic spending trends, bill increase detection, cash-crunch warnings, budget suggestions, recurring charge insights, Safe to Spend forecasts, unusual spending detection, user settings, explainable details, and privacy-safe notification suggestions.

## Xcode Simulator Testing

Open `BudgetPal.xcodeproj`, select the `BudgetPal` scheme, choose an iPhone Simulator, and run. Opening `Package.swift` is still useful for package-level work, but Simulator app testing should use the Xcode project.

## Implementation Roadmap Snapshot

As of 2026-05-09, phases 1, 2, 3, 4, 6, and 7 are being integrated in the runnable app with explicit separation between completed app behavior, compileable service contracts, and external-provider work that still requires real credentials, Apple/Firebase configuration, and production QA.

- Phase 1 now has a runnable manual-budgeting surface with onboarding, local persistence, editable records, category assignment, per-occurrence recurring bill payment overrides, reminder preferences, dashboard quick actions, and app-level persistence tests.
- Phase 2 has deterministic parser/review contracts plus persisted Review Inbox UI with edit-before-confirmation, reject, defer, merge, duplicate/missing-field flags, and a local sample scan. Gmail sync is scoped to proposed bills from deterministic/shared patterns only; expenses remain manual-only. Live Gmail OAuth, Gmail API fetching, and production token configuration still require app credentials.
- Phase 3 has opt-in AI assistance contracts for Supabase `/functions/v1/ai-assist`, OpenAI model defaults, persisted OpenAI settings, form draft/category suggestions, recurrence suggestions, and deterministic insight explanations. AI may assist watched-merchant Gmail fallback as proposals only and never creates trusted records.
- Phase 4 has privacy-safe launch signal contracts and a support/settings surface. Firebase SDK installation, signing, archive upload, App Store metadata, and launch QA remain release-configuration work.
- Phase 6 has trusted-record profile sync policy contracts, Supabase-backed service boundaries, account UI state, backup/delete/export manifests, and tests. Production Supabase project configuration and full deletion edge-function support remain pending.
- Phase 7 has deterministic insights wired into the dashboard, detail screens, persisted settings, and reminder suggestion approval/dismissal. AI narrative summaries remain intentionally deferred.

## How AI Agents Should Update Checklists

- Read this README, the current phase doc, [05-technical-architecture.md](05-technical-architecture.md), and [06-ai-working-context.md](06-ai-working-context.md) before coding.
- Check off an item only when implementation or documentation evidence exists in the repo.
- When marking an item done, add a `Notes:` update with the evidence, such as file paths, test names, or a linked decision.
- Do not delete checklist items unless they are moved to [07-open-questions-and-decisions.md](07-open-questions-and-decisions.md) with a reason.
- Record abandoned approaches under `Risks / Dead Code Watch` in the relevant phase doc or in the decision log.
- Update `Last Updated:` in any touched phase document using `YYYY-MM-DD`.

## Definition Of Done For Keeping Docs Current

Planning docs are current when:

- `Current Phase` above matches the phase being implemented.
- The touched phase document reflects the real implementation status.
- New architecture choices are recorded in [05-technical-architecture.md](05-technical-architecture.md) or the decision log.
- New risks, abandoned approaches, or intentionally deferred work are captured.
- Every completed checklist item includes evidence in `Notes:`.
- Any code behavior that changes product scope, privacy boundaries, data ownership, or external integrations is documented before the AI session ends.
