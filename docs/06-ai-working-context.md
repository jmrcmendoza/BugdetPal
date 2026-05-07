# AI Working Context

These rules keep future AI sessions aligned with BudgetPal's durable planning docs and reduce stale code, hidden assumptions, and undocumented architecture changes.

## Before Coding

Future AI agents should read:

1. [README.md](README.md) for the current phase.
2. The current phase document.
3. [05-technical-architecture.md](05-technical-architecture.md) for platform, data, privacy, and architecture boundaries.
4. [07-open-questions-and-decisions.md](07-open-questions-and-decisions.md) for assumptions and unresolved decisions.

If the requested work touches another phase, read that phase document too.

## Planning Rules

- Treat Markdown docs as the planning source of truth.
- Keep Phase 1 manual-first unless the current phase pointer changes.
- Do not introduce Gmail, Outlook, parser, AI, or backend requirements into Phase 1 unless a documented decision changes scope.
- Keep user-confirmed structured records as the trusted financial state.
- Keep parser candidates and AI output as proposed records until reviewed.
- Do not assume iOS can read SMS, iMessage, other apps' notifications, Apple Mail, or third-party email apps without explicit provider APIs.

## Checklist Update Rules

- Check off an item only when implementation or documentation evidence exists.
- Add a `Notes:` update whenever marking an item done.
- Include evidence such as file paths, tests, screenshots, decisions, or implementation notes.
- Update `Last Updated:` in the touched phase doc.
- Do not delete checklist items unless they are moved to [07-open-questions-and-decisions.md](07-open-questions-and-decisions.md) with a reason.
- Add newly discovered work as checklist items only when it belongs to the phase scope and has a concrete `Done when`.

## Avoiding Dead Code And Stale Plans

- Remove unused prototypes before marking related work done.
- If an approach is abandoned, record it under `Risks / Dead Code Watch` or the decision log.
- Do not leave disconnected models, services, screens, feature flags, parser rules, prompts, or fixtures without documenting their status.
- Prefer extending established app patterns over creating parallel implementations.
- When introducing a new architecture pattern, document why it exists and what it replaces.

## Documentation Expectations

Update docs during the same AI session when code changes affect:

- Product scope.
- Current phase.
- Data model.
- Privacy behavior.
- OAuth or provider integration.
- AI parsing boundary.
- Safe to Spend calculation.
- Persistence.
- Analytics, crash reporting, or support flows.
- Known risks or abandoned code.

## Before Final Answer Checklist

Before ending a coding session, an AI agent should verify:

- The requested code or doc change is complete.
- Relevant tests or validation commands were run, or limitations are stated.
- Any touched checklist item has accurate status and notes.
- `docs/README.md` still has the single current phase pointer.
- Architectural or privacy-impacting changes are documented.
- Dead code, abandoned approaches, or deferred decisions are recorded.
- The final answer names changed files and validation performed.
