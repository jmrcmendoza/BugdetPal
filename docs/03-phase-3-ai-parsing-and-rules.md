# Phase 3 - AI Parsing And Rules

AI-assisted extraction for messy finance emails. Deterministic parser rules remain the source of truth, and AI suggestions become trusted only after user confirmation and rule-backed validation.

## Phase Status

Status: Not Started
Last Updated: 2026-05-07
Owner: AI/User

## Scope

Phase 3 improves extraction quality for inconsistent emails, unusual merchants, ambiguous payment states, and messy receipts. AI may suggest fields or parser rules, but confirmed structured records remain the trusted financial state.

## Rule Ownership

Deterministic parser rules should remain the accounting source of truth. AI can assist with extraction, propose labels, suggest missing fields, and recommend new patterns, but any durable behavior should be captured in tested rules or reviewable rule configuration.

## Pattern Learning

When a user confirms or edits an AI-assisted proposal, the app may learn a pattern for similar future emails. Learning must be explainable, reversible where practical, and protected by regression fixtures.

## Checklist

- [ ] Define AI parsing boundary
  - Context: AI should assist messy extraction without becoming the trusted accounting engine.
  - Done when: Documentation and code boundaries show what data AI may receive, what it may return, and which deterministic validation must run before review.
  - Notes:

- [ ] Add confidence scoring model
  - Context: Users need to know which extracted records are reliable and which need careful review.
  - Done when: Proposed records include confidence scores and reasons derived from parser evidence, AI evidence, or missing-field signals.
  - Notes:

- [ ] Implement low-confidence review treatment
  - Context: Ambiguous extraction should be visible and editable before saving.
  - Done when: The review queue highlights low-confidence items, missing fields, and conflicts without saving them automatically.
  - Notes:

- [ ] Add AI-assisted extraction path
  - Context: Messy emails may not fit deterministic parser rules.
  - Done when: Selected candidate emails can be sent through an AI extraction boundary that returns proposed fields for review with source metadata and confidence.
  - Notes:

- [ ] Validate AI output against deterministic rules
  - Context: AI output must not bypass field validation, duplicate checks, or trusted-state rules.
  - Done when: AI-assisted proposals pass the same schema validation, duplicate detection, and review requirements as deterministic proposals.
  - Notes:

- [ ] Implement user-confirmed pattern learning
  - Context: User corrections should improve future extraction for similar senders or templates.
  - Done when: Confirmed edits can create or update reviewable parser patterns without changing historical trusted records unexpectedly.
  - Notes:

- [ ] Build rule creation workflow
  - Context: Durable AI suggestions should become explicit rules when they prove useful.
  - Done when: A developer or approved internal workflow can turn repeated confirmed patterns into deterministic rules with tests.
  - Notes:

- [ ] Add regression fixtures for messy emails
  - Context: AI and parser changes need protection against silent extraction regressions.
  - Done when: Representative anonymized fixtures cover receipts, bills, payments, income, refunds, subscriptions, and ambiguous emails.
  - Notes:

- [ ] Add privacy controls for AI parsing
  - Context: Sending email-derived content to an AI service is sensitive and requires explicit boundaries.
  - Done when: User consent, data minimization, redaction strategy, retention policy, and opt-out behavior are implemented and documented.
  - Notes:

- [ ] Document AI parsing decisions
  - Context: Future agents need to know which AI behaviors are allowed and which are intentionally forbidden.
  - Done when: Relevant implementation decisions are recorded in `docs/05-technical-architecture.md` or `docs/07-open-questions-and-decisions.md`.
  - Notes:

## Risks / Dead Code Watch

- Risk: AI output is accidentally saved as financial state without user confirmation.
- Why it matters: This violates the product trust model and may create incorrect budgets.
- Mitigation: Require review and deterministic validation for every AI-assisted proposal.

- Risk: Learned patterns become invisible behavior that users and developers cannot inspect.
- Why it matters: Invisible rules make corrections hard and can create repeated mistakes.
- Mitigation: Store learned patterns in reviewable configuration and cover them with fixtures.

- Risk: AI prompt experiments remain in production paths after being superseded.
- Why it matters: Stale prompts can produce inconsistent parsing behavior.
- Mitigation: Record retired prompt versions here or in the decision log and remove unused prompt paths.
