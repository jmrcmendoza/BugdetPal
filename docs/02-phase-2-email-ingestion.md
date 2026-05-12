# Phase 2 - Email Ingestion

Gmail-first OAuth integration for discovering finance emails and proposing detected bills for user review before saving.

## Phase Status

Status: In Progress
Last Updated: 2026-05-09
Owner: AI/User

## Scope

Phase 2 adds Gmail ingestion only after the manual financial model is working. Outlook support remains deferred. Detected bill items are proposals until the user confirms them. Expenses remain manual-only, including cash, debit-card, shopping, delivery, and receipt records.

## Gmail-First Integration Plan

- Use Gmail OAuth first with least-privilege scopes practical for the email discovery flow.
- Ask the user to connect Gmail only when they choose email scanning.
- Let users control sync boundaries, such as date range, labels, or finance-only query filters where feasible.
- Store only the minimum message metadata and extracted fields needed for review, audit, and duplicate prevention.
- Keep confirmed structured records separate from raw detected candidates.

## Parser Pipeline

1. Discover candidate finance emails.
2. Filter likely receipts, bills, payment confirmations, subscriptions, refunds, and income notifications.
3. Parse approved/local patterns and deterministic fields such as sender, subject, amount, payee, bill due date, and payment state.
4. Create proposed bill records with source references and confidence.
5. Send proposals to review queue.
6. Save only user-confirmed records to trusted financial state.

## Bill-Scoped AI Fallback

- Gmail scanning may enqueue only bill proposals from deterministic/shared parser patterns.
- AI fallback is retired for Gmail because bank statement emails and password-protected SOA attachments do not provide reliable parseable data.
- Emails without bill amount and due date in the body are skipped instead of sent to AI.
- User expenses are still created manually.

## Checklist

- [x] Define Gmail OAuth scopes and consent copy
  - Context: Users need clear, privacy-preserving consent before any mailbox access.
  - Done when: Required Gmail scopes, consent-screen text, and in-app explanation are documented and mapped to product behavior.
  - Notes: Implemented `GmailOAuthScope` and `GmailConsentPolicy` in `Sources/BudgetPalCore/EmailIngestionModels.swift`, with tests in `Tests/BudgetPalCoreTests/EmailIngestionModelsTests.swift`. Initial Gmail scopes are `profile`, `email`, and `https://www.googleapis.com/auth/gmail.readonly`; this supports user identity display plus read-only Gmail discovery/parsing while preventing mailbox mutation. Consent copy states that BudgetPal scans only user-selected boundaries and creates proposals for review. Disconnect copy states that future scans stop, stored token state is removed, and already confirmed budget records remain because the user approved them. See `docs/07-open-questions-and-decisions.md` decision dated 2026-05-08.

- [ ] Implement Gmail OAuth connection
  - Context: Gmail is the first automated ingestion provider.
  - Done when: A user can connect and disconnect Gmail, token state is handled securely, and the app reflects connection status.
  - Notes:

- [ ] Implement sync boundary controls
  - Context: Privacy-first ingestion requires user control over what the app scans.
  - Done when: Users can choose supported scan boundaries before scanning and the sync job respects those boundaries.
  - Notes:

- [ ] Build finance-email discovery
  - Context: The app needs to find likely finance-related messages without treating the entire mailbox as product data.
  - Done when: A scan produces candidate messages using documented Gmail queries, sender heuristics, labels, or metadata filters.
  - Notes:

- [ ] Build candidate filtering
  - Context: Discovery will include false positives that should not reach the review queue.
  - Done when: Candidate messages are classified into finance-relevant or ignored groups with logged reasons suitable for debugging.
  - Notes:

- [x] Implement deterministic parser pipeline
  - Context: Receipt, bill, payment, and income parsing should be explainable and testable before AI assistance.
  - Done when: Parser stages produce structured proposed records with source, amount, date, merchant/payee, category hint, and confidence fields.
  - Notes: Implemented `DeterministicEmailParser`, `EmailMessageContent`, confidence reasons, deterministic kind/amount/date/payee/category extraction, and proposed-record creation in `Sources/BudgetPalCore/EmailParsingAndReview.swift`. Covered by `testDeterministicParserCreatesProposalsFromMessyFixtures` in `Tests/BudgetPalCoreTests/EmailParsingAndReviewTests.swift` using `Tests/BudgetPalCoreTests/Fixtures/messy-email-fixtures.json`.

- [x] Build core review queue contract
  - Context: Detected records must be confirmed before affecting trusted financial state.
  - Done when: Core code can confirm, edit-by-confirmation, reject, merge, or defer proposed records, and only confirmed items become income, bills, or expenses.
  - Notes: Implemented in-memory core review queue contracts in `ProposedRecordReviewQueue`, `ReviewQueueItem`, `ReviewAttentionFlag`, `ProposedRecordConfirmationInput`, and `TrustedFinancialRecord` in `Sources/BudgetPalCore/EmailParsingAndReview.swift`. Tests cover confirm-to-trusted conversion only after review, low-confidence/missing-field treatment, reject, defer, and merge in `Tests/BudgetPalCoreTests/EmailParsingAndReviewTests.swift`. This is not a complete user-facing review queue.

- [x] Build user-facing review queue UI and persistence
  - Context: Detected records need durable review state and user-visible controls before Gmail scanning can be tested end to end.
  - Done when: Users can open pending proposals, edit fields before confirmation, reject, merge, defer, and return after app restart without losing review state.
  - Notes: Implemented a persisted Review Inbox in `Sources/BudgetPalApp/BudgetPalApp.swift` and `Sources/BudgetPalApp/BudgetPalStore.swift`. Users can inspect pending proposals, edit confirmation fields, confirm, reject, defer, and merge with another pending item; review state persists through `BudgetPalLocalState.reviewQueue`. A local sample scan exercises deterministic parsing without live Gmail credentials. Live Gmail OAuth/fetching remains unchecked provider work.

- [x] Add duplicate detection
  - Context: Email scans may repeatedly encounter the same bill, receipt, or payment notice.
  - Done when: Proposed records are matched against existing proposals and confirmed records using stable source metadata and financial fields.
  - Notes: Core scaffolding exists in `ProposedRecordDuplicateKey` and `ProposedRecordDuplicateDetector` with tests in `Tests/BudgetPalCoreTests/EmailIngestionModelsTests.swift`. Duplicate detection is now integrated into `ProposedRecordReviewQueue.enqueue(_:)`, where duplicate proposals are flagged with `ReviewAttentionFlag.duplicateCandidate` against existing queue items and confirmed source fingerprints. Covered by `testReviewQueueFlagsLowConfidenceAndDuplicatesWithoutSaving`.

- [ ] Implement privacy handling for email data
  - Context: Email access is sensitive and should minimize retention and exposure.
  - Done when: Data retention rules, local/backend storage boundaries, token handling, and deletion behavior are implemented and documented.
  - Notes: Partial core handling exists: `EmailMessageContent` is a transient parser input, `EmailIngestionPrivacy.redactedDebugSummary(for:)` excludes raw sender, subject, snippet, and body text, and `testPrivacySummaryDoesNotRetainRawBodyText` covers the parser privacy boundary. This remains unchecked until token handling, retention rules, deletion behavior, and storage boundaries are implemented.

- [ ] Implement ingestion failure states
  - Context: OAuth, network, quota, parsing, and permission errors need clear recovery paths.
  - Done when: Users see actionable states for expired tokens, denied permissions, no candidates, quota limits, parser failures, and retryable sync errors.
  - Notes:

- [x] Add Phase 2 tests and fixtures
  - Context: Parser and review behavior must be stable before AI-assisted extraction.
  - Done when: Tests cover OAuth state handling where practical, sync boundaries, parser fixtures, duplicate detection, review queue state changes, and failure states.
  - Notes: Added messy email regression fixtures at `Tests/BudgetPalCoreTests/Fixtures/messy-email-fixtures.json` for receipt, bill, income, and ambiguous payment emails. `Tests/BudgetPalCoreTests/EmailParsingAndReviewTests.swift` covers parser fixtures, duplicate handling in the queue, confirm/reject/defer/merge review state changes, and privacy redaction. Existing `Tests/BudgetPalCoreTests/EmailIngestionModelsTests.swift` covers OAuth scope policy, sync-boundary validation, duplicate-key helpers, proposal validation, and redacted debug summaries. Failure-state enum coverage exists in `EmailSyncFailure`, but provider UI recovery remains part of unchecked live Gmail work.

## Risks / Dead Code Watch

- Risk: Raw email content becomes a hidden source of financial truth.
- Why it matters: The trusted state should be user-confirmed structured records, not mailbox content.
- Mitigation: Treat parsed items as proposals and require review before saving.

- Risk: Gmail-specific logic spreads through the core budgeting model.
- Why it matters: Outlook support and future providers will be harder to add.
- Mitigation: Keep provider-specific code behind ingestion interfaces and shared proposed-record types.

- Risk: Parser experiments leave unused rules or fixture formats.
- Why it matters: Stale parsing paths can create inconsistent proposals.
- Mitigation: Record retired parser rules here or in the decision log and remove unused rule paths before marking parser tasks done.

- Risk: Core proposal, parser, and review types are mistaken for a complete live Gmail feature.
- Why it matters: `EmailIngestionModels.swift` and `EmailParsingAndReview.swift` define the provider boundary, proposed-record contract, deterministic parser, review queue, duplicate key, privacy summary, failure enums, and sync-boundary model, but they do not connect Gmail, fetch messages, persist review state, or provide review UI.
- Mitigation: Keep OAuth, discovery, candidate filtering, full privacy handling, and full failure-state checklist items unchecked until working implementation and tests exist.
