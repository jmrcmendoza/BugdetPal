# Phase 3 - AI Assistance And Rules

Opt-in AI assistance for user-initiated drafts, category suggestions, recurrence suggestions, and explanations over trusted BudgetPal data. Deterministic parser rules remain the email source of truth.

## Phase Status

Status: AI assistance boundary implemented; Supabase Edge Function deployment pending
Last Updated: 2026-05-12
Owner: AI/User

## Scope

Phase 3 uses AI only when the user explicitly asks for help. AI may draft income, bill, or expense form fields from natural language, suggest an existing expense category, suggest possible recurring records from trusted records, or explain deterministic insights. It must never save records, change Safe to Spend, parse Gmail, read password-protected attachments, or create financial state without user action.

## Rule Ownership

Deterministic parser rules should remain the accounting source of truth. AI can assist with extraction, propose labels, suggest missing fields, and recommend new patterns, but any durable behavior should be captured in tested rules or reviewable rule configuration.

## Secret Handling

OpenAI API keys must only be configured as Supabase Edge Function or local development secrets for the `/parse-email` and `/ai-assist` endpoints. They must never be added to the iOS app bundle, Swift source, checked-in `.env` files, plist files, analytics payloads, support diagnostics, or CloudKit records. Local developers can copy `.env.example` to an ignored `.env` file and set `OPENAI_API_KEY` there when running the local endpoint.

Endpoint configuration:

- Run contract tests with `npm run test:serverless`.
- Run the local endpoint with `npm run dev:parse-email`; it listens at `http://localhost:8787/ai-assist` and `http://localhost:8787/parse-email` for compatibility, and reads `.env` via Node's `--env-file` support.
- Debug app builds default AI assistance to `http://127.0.0.1:8787/ai-assist`.
- Release app builds default AI assistance to `https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/ai-assist`, unless overridden by the `BudgetPalAIParsingEndpointURL` Info.plist value.
- In Supabase, set `OPENAI_API_KEY`, `OPENAI_DEFAULT_MODEL`, `OPENAI_FALLBACK_MODEL`, `AI_BETA_WHITELIST_JSON`, and `APPROVED_PATTERNS_JSON` before enabling production AI assistance. AI beta whitelist entries may match verified Apple Sign-In IDs or hashed verified Supabase Profile emails.

## Pattern Learning

Pattern learning remains tied to user-confirmed parser proposals from deterministic/shared email patterns. AI-generated drafts do not create shared parser patterns.

## AI Assistance Boundary

- The existing OpenAI automations toggle is the master opt-in for all AI actions.
- AI actions are user-initiated from forms or insight details; Gmail sync does not call AI.
- AI outputs are drafts, suggestions, or explanations only. They do not save, confirm, or mutate trusted state.
- AI requests may include user-entered text, existing category names, trusted record summaries, or deterministic insight payloads. They must not include OAuth tokens, raw Gmail content, password-protected attachments, account numbers, or credential material.

## Phase 2 Dependency Check

Phase 3 implementation must not start until Phase 2 has a stable proposed-record and review-queue foundation. As of 2026-05-08, the core blocker is resolved: `Sources/BudgetPalCore/EmailIngestionModels.swift` defines untrusted `ProposedFinancialRecord`, confidence, source references, duplicate keys, and privacy debug summaries; `Sources/BudgetPalCore/EmailParsingAndReview.swift` defines deterministic parsing, review attention flags, duplicate-aware queueing, and confirm/reject/defer/merge review actions; tests live in `Tests/BudgetPalCoreTests/EmailIngestionModelsTests.swift` and `Tests/BudgetPalCoreTests/EmailParsingAndReviewTests.swift`; parser fixtures live in `Tests/BudgetPalCoreTests/Fixtures/messy-email-fixtures.json`.

Decision: AI parsing behavior may now be implemented against the core boundary, provided every AI result is converted into a `ProposedFinancialRecord`, enters `ProposedRecordReviewQueue`, receives deterministic validation and duplicate treatment, and remains excluded from trusted financial state until user confirmation. Live Gmail OAuth, discovery, persistence, and review UI are still Phase 2 product work, but they no longer block core AI-boundary development.

## Remaining Phase 2 Product Dependencies

The core Phase 3 boundary can proceed, but app/provider integration should not assume these Phase 2 product pieces exist yet:

- Gmail OAuth connection and disconnect, including secure token state.
- User-controlled sync boundaries that are enforced by scans.
- Finance-email discovery and candidate filtering with logged ignore reasons.
- Privacy handling for email-derived retention, deletion, minimized storage, and redacted logging.
- Failure states for OAuth, permissions, quota, sync, no candidates, parser failures, and retryable provider errors.
- Persistence and UI for review queue state.

Phase 3 work should stay inside the `BudgetPalCore` parser/review boundary until these product layers exist.

## Checklist

- [x] Define AI assistance boundary
  - Context: AI should help users draft or understand records without becoming the trusted accounting engine.
  - Done when: Documentation and code boundaries show what data AI may receive, what it may return, and which user action is required before changes.
  - Notes: Added `AIRecordDraft`, `AICategorySuggestion`, `AIRecurringSuggestion`, `AIInsightSummary`, and `AIAssistanceClient` contracts in `Sources/BudgetPalCore/IntegrationServiceModels.swift`. The active serverless boundary is `/ai-assist`.

- [x] Add confidence scoring model
  - Context: Users need to know which extracted records are reliable and which need careful review.
  - Done when: Proposed records include confidence scores and reasons derived from parser evidence, AI evidence, or missing-field signals.
  - Notes: AI responses reuse `ParserConfidence` and include `evidenceReasons`; tests verify AI responses validate into untrusted proposals before review.

- [ ] Implement low-confidence review treatment
  - Context: Ambiguous extraction should be visible and editable before saving.
  - Done when: The review queue highlights low-confidence items, missing fields, and conflicts without saving them automatically.
  - Notes: Phase 2 review queue now flags low confidence, missing fields, and duplicates in `ReviewAttentionFlag`; AI-specific review reasons still need implementation.

- [x] Add AI-assisted draft and explanation paths
  - Context: Users may benefit from natural-language drafts, category suggestions, recurrence suggestions, and plain-language insight explanations.
  - Done when: User-initiated actions can call `/ai-assist` and return drafts/suggestions without saving financial state.
  - Notes: Added `api/ai-assist.mjs`, Supabase `ai-assist` Edge Function, local dev routing, Swift `HTTPAIAssistanceClient`, store methods, and form/insight entry points.

- [x] Validate AI output against deterministic rules
  - Context: AI output must not bypass field validation, duplicate checks, or trusted-state rules.
  - Done when: AI-assisted proposals pass the same schema validation, duplicate detection, and review requirements as deterministic proposals.
  - Notes: `AIEmailParsingResponse.proposedRecord(...)` routes AI fields through the same `ProposedFinancialRecord` validation used by deterministic parsing. Review queue flags and duplicate detection continue to apply before confirmation.

- [ ] Implement user-confirmed pattern learning
  - Context: User corrections should improve future extraction for similar senders or templates.
  - Done when: Confirmed edits can create or update reviewable parser patterns without changing historical trusted records unexpectedly.
  - Notes: Review queue confirmation exists. Pattern learning should remain tied to parser-confirmed email proposals, not AI record drafts.

- [ ] Build rule creation workflow
  - Context: Durable AI suggestions should become explicit rules when they prove useful.
  - Done when: A developer or approved internal workflow can turn repeated confirmed patterns into deterministic rules with tests.
  - Notes: Deterministic parser and fixture format now exist; rule creation workflow still needs implementation.

- [ ] Add regression fixtures for messy emails
  - Context: AI and parser changes need protection against silent extraction regressions.
  - Done when: Representative anonymized fixtures cover receipts, bills, payments, income, refunds, subscriptions, and ambiguous emails.
  - Notes: Phase 2 fixtures exist at `Tests/BudgetPalCoreTests/Fixtures/messy-email-fixtures.json`; Phase 3 should extend that fixture format for AI-assisted cases.

- [x] Add privacy controls for AI parsing
  - Context: Sending email-derived content to an AI service is sensitive and requires explicit boundaries.
  - Done when: User consent, data minimization, redaction strategy, retention policy, and opt-out behavior are implemented and documented.
  - Notes: Added persisted `AIEmailParsingSettings` and Settings UI opt-in/opt-out. The request contract is minimized/redacted by design. A deployed endpoint and production retention enforcement remain pending.

- [ ] Document AI parsing decisions
  - Context: Future agents need to know which AI behaviors are allowed and which are intentionally forbidden.
  - Done when: Relevant implementation decisions are recorded in `docs/05-technical-architecture.md` or `docs/07-open-questions-and-decisions.md`.
  - Notes: Initial blocking and unblock decisions are documented in `docs/07-open-questions-and-decisions.md`; implementation-specific AI decisions still need to be recorded as Phase 3 is built.

## Risks / Dead Code Watch

- Risk: Phase 3 AI parsing is built against live Gmail or persistence assumptions that do not exist yet.
- Why it matters: The core parser and review foundation now exists, but live OAuth, message fetching, persistence, and review UI are still incomplete Phase 2 product work.
- Mitigation: Keep Phase 3 AI work inside `BudgetPalCore` boundaries until app/provider layers exist; every AI result must become a proposed record and enter the review queue.

- Risk: AI output is accidentally saved as financial state without user confirmation.
- Why it matters: This violates the product trust model and may create incorrect budgets.
- Mitigation: Require review and deterministic validation for every AI-assisted proposal.

- Risk: Learned patterns become invisible behavior that users and developers cannot inspect.
- Why it matters: Invisible rules make corrections hard and can create repeated mistakes.
- Mitigation: Store learned patterns in reviewable configuration and cover them with fixtures.

- Risk: AI prompt experiments remain in production paths after being superseded.
- Why it matters: Stale prompts can produce inconsistent parsing behavior.
- Mitigation: Record retired prompt versions here or in the decision log and remove unused prompt paths.
