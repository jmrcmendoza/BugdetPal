# BudgetPal Product Brief

## Vision

BudgetPal helps people understand what money is actually available after income, bills, recurring obligations, and everyday expenses are accounted for. The app should feel calm, practical, and trustworthy: a daily money companion focused on clarity rather than financial jargon.

## Target Users

- People who know their headline bank balance but are unsure what is safe to spend.
- People juggling recurring bills, irregular expenses, and paid/unpaid obligations.
- People who want bill and spending awareness without building a full spreadsheet.
- Privacy-conscious users who expect clear control over financial records and connected email data.

## Core Value Proposition

BudgetPal tracks income, bills, expenses, paid/unpaid state, and Safe to Spend so users can answer: "How much can I spend without hurting my bills or near-term obligations?"

## App Store Positioning

App name: `BudgetPal: Bills & Money`

Positioning line: BudgetPal helps you track bills, income, expenses, and what is safe to spend.

## MVP Boundaries

The MVP is a native iOS budgeting app with manual entry first. It proves the financial model, dashboard, bill tracking, and expense review experience before adding automated email ingestion.

Included in MVP:

- Income source setup.
- Recurring bill setup.
- Manual expense entry.
- Categories.
- Paid/unpaid bill state.
- Safe to Spend calculation.
- Local persistence.
- Basic reminders.

Deferred beyond MVP:

- Gmail and Outlook email ingestion.
- AI-assisted parsing.
- Bank account aggregation.
- Android app.
- Web app.
- Shared household accounts.
- Full accounting, tax, investment, or credit advisory features.

## Non-Goals

- BudgetPal is not a bank, payment processor, or bill-pay service.
- BudgetPal is not a replacement for professional financial advice.
- BudgetPal is not a double-entry accounting system.
- BudgetPal should not treat AI output as trusted financial state without user confirmation.
- BudgetPal should not require email access for the Phase 1 experience.

## Main App Flows

### Onboarding

Goal: establish the user's budget period, currency assumptions, reminder preferences, and optional privacy explanation.

Flow:

1. Welcome and short product promise.
2. Choose budget cadence, such as monthly or pay-cycle based.
3. Add first income source or skip to dashboard.
4. Add recurring bills or skip to dashboard.
5. Confirm local-first privacy model and notification permission timing.

### Income Setup

Goal: create reliable income records that feed budget availability.

Flow:

1. Add income source name.
2. Enter amount.
3. Choose recurrence or one-time income.
4. Choose next expected date.
5. Save and show effect on Safe to Spend.

### Bill Setup

Goal: create recurring or one-time obligations with due dates and paid/unpaid state.

Flow:

1. Add bill name.
2. Enter amount.
3. Choose due date and recurrence.
4. Choose category.
5. Set reminder preference.
6. Save as unpaid by default unless marked paid.

### Email Scan

Phase: Phase 2 and later.

Goal: discover candidate finance emails, extract possible bills, receipts, payments, and income, and send them to user review before saving.

Flow:

1. User connects Gmail with OAuth.
2. User chooses sync boundaries.
3. App scans permitted messages for finance candidates.
4. Parser creates proposed records.
5. User reviews and confirms, edits, or rejects each proposed item.
6. Confirmed records become trusted financial state.

### Transaction Review

Goal: keep detected or manually entered records accurate before they affect financial state.

Flow:

1. Show pending items with source, amount, merchant/payee, date, and category.
2. Highlight confidence and missing fields when relevant.
3. Let user confirm, edit, merge, or reject.
4. Save only confirmed structured records.

### Dashboard

Goal: answer "What is safe to spend?" quickly.

Flow:

1. Show Safe to Spend.
2. Show upcoming unpaid bills.
3. Show current budget period income and expenses.
4. Show paid/unpaid progress.
5. Provide quick actions for income, bill, and expense entry.

## MVP Success Criteria

- A user can create a complete manual monthly budget.
- Safe to Spend updates predictably after income, bills, expenses, and paid/unpaid changes.
- The dashboard explains the user's near-term financial state without requiring email integration.
- The data model supports future automated proposals without mixing unconfirmed data into trusted records.
