import XCTest
import BudgetPalCore
@testable import BudgetPalApp

@MainActor
final class BudgetPalStoreTests: XCTestCase {
    func testAIParsingEndpointConfigurationUsesLocalDebugAndVercelReleaseURLs() {
        XCTAssertEqual(
            BudgetPalConfiguration.aiParsingEndpointURL(for: .debug),
            URL(string: "http://127.0.0.1:8787/parse-email")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.aiParsingEndpointURL(for: .release),
            URL(string: "https://budgetpal.vercel.app/api/parse-email")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.aiAssistanceEndpointURL(for: .debug),
            URL(string: "http://127.0.0.1:8787/ai-assist")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.aiAssistanceEndpointURL(for: .release),
            URL(string: "https://budgetpal.vercel.app/api/ai-assist")
        )

        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )

        XCTAssertEqual(store.configuredAIParsingEndpointURL, BudgetPalConfiguration.aiParsingEndpointURL)
        XCTAssertEqual(store.configuredAIAssistanceEndpointURL, BudgetPalConfiguration.aiAssistanceEndpointURL)
    }

    func testTemporaryGmailSyncBoundaryStartsAtBeginningOfMayForBroaderEarlyScans() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )

        let boundary = store.temporaryGmailSyncBoundary

        XCTAssertEqual(store.temporaryGmailLastSyncCheckpoint, date("2026-05-01T00:00:00Z"))
        XCTAssertEqual(isoDate(boundary.startDate), "2026-05-01")
        XCTAssertEqual(boundary.includedLabelIDs, [])
        XCTAssertEqual(boundary.excludedLabelIDs, ["TRASH", "SPAM"])
        XCTAssertEqual(boundary.providerQuery, "after:2026/4/30")
        XCTAssertEqual(boundary.maxMessages, 500)
    }

    func testLocalAccountPersistsAndUnlockSessionExpiresAfterConfiguredDuration() throws {
        let url = temporaryURL()
        let credentials = MemoryCredentialStore()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: credentials,
            exchangeRateClient: StaticExchangeRateClient(),
            sessionDuration: 30 * 24 * 60 * 60
        )
        store.load()

        store.createLocalAccount(password: "private", homeCurrency: .php)

        XCTAssertTrue(store.hasLocalAccount)
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(store.state.preferences.currencyCode, "PHP")
        XCTAssertGreaterThan(try XCTUnwrap(store.state.localAccount.sessionExpiresAt), Date().addingTimeInterval(29 * 24 * 60 * 60))

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: credentials,
            exchangeRateClient: StaticExchangeRateClient()
        )
        reloaded.load()

        XCTAssertTrue(reloaded.hasLocalAccount)
        XCTAssertTrue(reloaded.isUnlocked)
        reloaded.lock()
        XCTAssertFalse(reloaded.isUnlocked)
        reloaded.unlock(password: "private")
        XCTAssertTrue(reloaded.isUnlocked)
    }

    func testExpiredLocalAccountSessionRequiresPasswordAgain() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sessionDuration: -1
        )
        store.load()

        store.createLocalAccount(password: "private", homeCurrency: .usd)

        XCTAssertTrue(store.hasLocalAccount)
        XCTAssertFalse(store.isUnlocked)
        XCTAssertEqual(store.state.preferences.currencyCode, "USD")
    }

    func testGmailAndOpenAITogglesDefaultOffAndPersistIndependently() throws {
        let url = temporaryURL()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        XCTAssertFalse(store.state.preferences.gmailSyncEnabled)
        XCTAssertFalse(store.state.aiParsingSettings.isEnabled)

        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(true)

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        reloaded.load()

        XCTAssertTrue(reloaded.state.preferences.gmailSyncEnabled)
        XCTAssertTrue(reloaded.state.aiParsingSettings.isEnabled)
        XCTAssertTrue(reloaded.state.preferences.aiParsingEnabled)
        XCTAssertEqual(reloaded.state.aiParsingSettings.endpointURL, BudgetPalConfiguration.aiAssistanceEndpointURL)
    }

    func testAIAssistanceRequiresOpenAIFlagAndDoesNotSaveDrafts() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recordDraft = AIRecordDraft(
            kind: .expense,
            name: "Groceries",
            amount: Money(amount: 850, currencyCode: "PHP"),
            date: date("2026-05-10T00:00:00Z"),
            categoryName: "Groceries",
            confidenceReasons: ["user_text"]
        )
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()

        let disabledDraft = await store.draftRecordFromText("groceries 850 today", preferredKind: .expense)
        XCTAssertNil(disabledDraft)
        XCTAssertEqual(aiClient.recordDraftRequests.count, 0)

        store.setOpenAIAutomationsEnabled(true)
        let draft = await store.draftRecordFromText("groceries 850 today", preferredKind: .expense)

        XCTAssertEqual(draft?.name, "Groceries")
        XCTAssertEqual(draft?.amount?.amount, Decimal(850))
        XCTAssertEqual(aiClient.recordDraftRequests.count, 1)
        XCTAssertTrue(store.state.expenses.isEmpty)
    }

    func testAIAssistanceDropsAbsurdBillDraftDates() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recordDraft = AIRecordDraft(
            kind: .bill,
            name: "Credit Card",
            amount: Money(amount: 5000, currencyCode: "PHP"),
            date: date("5420-01-05T00:00:00Z"),
            billAmountType: .variableEstimate,
            confidenceReasons: ["user_text"]
        )
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        store.setOpenAIAutomationsEnabled(true)

        let draft = await store.draftRecordFromText("credit card due every 5th", preferredKind: .bill)

        XCTAssertEqual(draft?.name, "Credit Card")
        XCTAssertNil(draft?.date)
        XCTAssertEqual(aiClient.recordDraftRequests.count, 1)
    }

    func testAIAssistanceTreatsBillDraftWithAmountAsFixed() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recordDraft = AIRecordDraft(
            kind: .bill,
            name: "Internet",
            amount: Money(amount: 1799, currencyCode: "PHP"),
            date: Date(),
            billAmountType: .variableEstimate,
            billSpendingTreatment: .expensesTrackedSeparately,
            confidenceReasons: ["amount_in_text"]
        )
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        store.setOpenAIAutomationsEnabled(true)

        let draft = await store.draftRecordFromText("internet bill 1799 every month", preferredKind: .bill)

        XCTAssertEqual(draft?.billAmountType, .fixed)
        XCTAssertEqual(draft?.billSpendingTreatment, .countsAsBill)
    }

    func testAIAssistanceSuggestsOnlyExistingExpenseCategories() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.categorySuggestion = AICategorySuggestion(categoryName: "Groceries", confidence: 0.9, reasons: ["merchant"])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        store.setOpenAIAutomationsEnabled(true)

        let categoryID = await store.suggestExpenseCategory(name: "Supermarket", amountText: "1200", currencyCode: "PHP")

        XCTAssertEqual(categoryID, store.expenseCategories.first { $0.name == "Groceries" }?.id)
        XCTAssertEqual(aiClient.categoryRequests.count, 1)
    }

    func testAIAssistanceSummarizesDeterministicInsightsWithoutChangingRecords() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.insightSummary = AIInsightSummary(text: "Your unpaid bills are reducing what is safe to spend.", caveats: ["No records were changed."])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        store.setOpenAIAutomationsEnabled(true)
        let insight = BudgetInsight(
            type: .safeToSpendForecast,
            tone: .informational,
            title: "Safe to Spend forecast",
            summary: "Safe to Spend is PHP 100.",
            generatedAt: date("2026-05-10T00:00:00Z"),
            detail: BudgetInsightDetail(
                explanation: "Derived from trusted records.",
                calculationInputs: ["Trusted bills"],
                sourceRecords: [],
                isProposal: false,
                changesFinancialState: false
            )
        )

        let summary = await store.summarizeInsightWithAI(insight)

        XCTAssertEqual(summary?.text, "Your unpaid bills are reducing what is safe to spend.")
        XCTAssertEqual(aiClient.insightRequests.count, 1)
        XCTAssertTrue(store.state.bills.isEmpty)
        XCTAssertTrue(store.state.expenses.isEmpty)
    }

    func testAIAssistanceSuggestsRecurringRecordsFromTrustedRecordsOnly() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recurringSuggestions = [
            AIRecurringSuggestion(sourceRecordIDs: [], frequency: .monthly, summary: "Looks monthly.")
        ]
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        store.setOpenAIAutomationsEnabled(true)
        store.addExpense(
            name: "Subscription",
            amountText: "199",
            date: date("2026-05-10T00:00:00Z"),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id),
            currencyCode: "PHP"
        )

        let suggestions = await store.recurringSuggestionsFromTrustedRecords()

        XCTAssertEqual(suggestions.first?.frequency, .monthly)
        XCTAssertEqual(aiClient.recurringRequests.count, 1)
        XCTAssertEqual(aiClient.recurringRequests.first?.records.count, 1)
    }

    func testConnectGmailUsesOAuthManagerWhenSyncIsEnabled() async throws {
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)

        await store.connectGmail()

        XCTAssertEqual(oauth.connectCallCount, 1)
        XCTAssertEqual(oauth.lastConfiguration?.clientID, BudgetPalConfiguration.gmailOAuthConfiguration.clientID)
        XCTAssertEqual(store.state.gmailConnectionState, oauth.result)
    }

    func testConnectGmailRequiresSyncOptIn() async throws {
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [])
        )
        store.load()

        await store.connectGmail()

        XCTAssertEqual(oauth.connectCallCount, 0)
        XCTAssertEqual(store.lastError, "Enable Gmail sync before connecting.")
    }

    func testSyncGmailNowFetchesAndEnqueuesParsedProposals() async throws {
        let envelope = try gmailEnvelope(
            senderDomain: "utility.example",
            sender: "billing@utility.example",
            subject: "Utility bill due",
            snippet: "Amount due $84.25",
            body: "Merchant: Utility Provider\nAmount due: $84.25\nDue date: 2026-05-04"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let gmailClient = FakeGmailClient(envelopes: [envelope])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: gmailClient
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertEqual(store.pendingReviewCount, 1)
        XCTAssertEqual(store.pendingReviewItems.first?.proposal.kind, .bill)
        XCTAssertEqual(store.pendingReviewItems.first?.proposal.merchantOrPayee, "Utility Provider")
        XCTAssertEqual(store.temporaryGmailLastSyncCheckpoint, date("2026-05-01T00:00:00Z"))
        XCTAssertEqual(gmailClient.observedBoundaries.last?.providerQuery, "after:2026/4/30")
        XCTAssertEqual(gmailClient.observedBoundaries.last?.startDate, date("2026-05-01T00:00:00Z"))
    }

    func testSyncGmailUsesApprovedPatternCacheBeforeGenericParser() async throws {
        let pattern = try approvedUtilityPattern()
        let sharedPatterns = FakeSharedPatternService(patterns: [pattern])
        let envelope = try gmailEnvelope(
            senderDomain: "utility.example",
            sender: "billing@utility.example",
            subject: "Monthly statement",
            snippet: "Your statement is ready",
            body: "Amount payable: PHP 1,234.56\nPayment deadline: 2026-05-20"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: sharedPatterns
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        let proposal = try XCTUnwrap(store.pendingReviewItems.first?.proposal)
        XCTAssertEqual(proposal.parserIdentifier, "parser-pattern-v1")
        XCTAssertEqual(proposal.merchantOrPayee, "Utility Provider")
        XCTAssertEqual(proposal.amount?.amount, Decimal(string: "1234.56"))
    }

    func testSyncGmailIgnoresApprovedExpensePatterns() async throws {
        let sharedPatterns = FakeSharedPatternService(patterns: [try approvedExpensePattern()])
        let envelope = try gmailEnvelope(
            senderDomain: "market.example",
            sender: "receipts@market.example",
            subject: "Receipt",
            snippet: "Your order total is PHP 257.00",
            body: "Order total: PHP 257.00\nDate: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: sharedPatterns
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; non-bill matches were ignored.")
    }

    func testSyncGmailDoesNotUseAIWhenDeterministicProposalIsMissingAmount() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .bill,
            amount: Money(amount: 249, currencyCode: "PHP"),
            dueDate: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "BPI Credit Card",
            categoryHint: "Credit Card",
            paymentState: .unpaid,
            billAmountType: .variableEstimate,
            billSpendingTreatment: .expensesTrackedSeparately,
            confidence: try ParserConfidence(score: 0.86, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "bpi.com.ph",
            sender: "BPI Cards <cards@bpi.com.ph>",
            subject: "BPI Credit Card statement",
            snippet: "Your statement is available",
            body: "Your credit card statement is ready for review. Due date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "BPI Credit Card",
            amountText: "1",
            amountType: .variableEstimate,
            spendingTreatment: .expensesTrackedSeparately,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; bill-like matches were missing an amount in the email body.")
    }

    func testSyncGmailDoesNotCallAIWhenOpenAIIsDisabled() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 199, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "foodpanda",
            categoryHint: "Food",
            paymentState: .paid(on: date("2026-05-10T00:00:00Z")),
            confidence: try ParserConfidence(score: 0.9, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "foodpanda.ph",
            sender: "foodpanda <contact@foodpanda.ph>",
            subject: "Your foodpanda bill",
            snippet: "Bill available",
            body: "Your order is ready for review. Date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "Foodpanda Credit Card",
            amountText: "1",
            amountType: .variableEstimate,
            spendingTreatment: .expensesTrackedSeparately,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(false)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailIgnoresDeterministicPurchaseReceipts() async throws {
        let envelope = try gmailEnvelope(
            senderDomain: "pandamart.ph",
            sender: "pandamart <contact@pandamart.ph>",
            subject: "Your pandamart order receipt",
            snippet: "Your order has been delivered",
            body: """
            Bananas PHP 88.00
            Yogurt PHP 120.00
            Delivery fee PHP 49.00
            Order total PHP 257.00
            Date: 2026-05-10
            """
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(false)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; non-bill matches were ignored.")
    }

    func testSyncGmailDoesNotCallAIForFixedBills() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .bill,
            amount: Money(amount: 249, currencyCode: "PHP"),
            dueDate: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "BPI Credit Card",
            paymentState: .unpaid,
            confidence: try ParserConfidence(score: 0.86, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "bpi.com.ph",
            sender: "BPI Cards <cards@bpi.com.ph>",
            subject: "BPI Credit Card statement",
            snippet: "Your statement is available",
            body: "Your credit card statement is ready for review. Due date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "BPI Credit Card",
            amountText: "1",
            amountType: .fixed,
            spendingTreatment: .countsAsBill,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailIgnoresNonBillAIResponses() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 249, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "BPI Credit Card",
            paymentState: .paid(on: date("2026-05-10T00:00:00Z")),
            confidence: try ParserConfidence(score: 0.86, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "bpi.com.ph",
            sender: "BPI Cards <cards@bpi.com.ph>",
            subject: "BPI Credit Card statement",
            snippet: "Your statement is available",
            body: "Your credit card statement is ready for review. Due date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "BPI Credit Card",
            amountText: "1",
            amountType: .variableEstimate,
            spendingTreatment: .expensesTrackedSeparately,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testConfirmingProposalCreatesSanitizedContributionPromptWithoutUploading() async throws {
        let sharedPatterns = FakeSharedPatternService(patterns: [])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: sharedPatterns
        )
        store.load()
        store.enqueueSampleScan()

        let item = try XCTUnwrap(store.pendingReviewItems.first)
        store.confirmProposal(
            item.id,
            name: "Grocery Market",
            amountText: "42.15",
            date: date("2026-05-08T00:00:00Z"),
            categoryID: nil
        )

        let submission = try XCTUnwrap(store.state.pendingPatternContributionPrompts.first)
        XCTAssertEqual(submission.pattern.approvalState, .pending)
        XCTAssertEqual(submission.pattern.match.senderDomain, "billing.example")
        let submittedCount = await sharedPatterns.submittedCount()
        XCTAssertEqual(submittedCount, 0)
    }

    func testPatternContributionUploadsOnlyAfterExplicitOptIn() async throws {
        let sharedPatterns = FakeSharedPatternService(patterns: [])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: sharedPatterns
        )
        store.load()
        store.enqueueSampleScan()
        let item = try XCTUnwrap(store.pendingReviewItems.first)
        store.confirmProposal(
            item.id,
            name: "Grocery Market",
            amountText: "42.15",
            date: date("2026-05-08T00:00:00Z"),
            categoryID: nil
        )
        let submission = try XCTUnwrap(store.state.pendingPatternContributionPrompts.first)

        await store.submitPatternContribution(submission.id)

        let submittedCount = await sharedPatterns.submittedCount()
        XCTAssertEqual(submittedCount, 1)
        XCTAssertTrue(store.state.pendingPatternContributionPrompts.isEmpty)
    }

    func testSubmittingStalePatternContributionIsHarmless() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        store.load()

        await store.submitPatternContribution(UUID())

        XCTAssertNil(store.lastError)
    }

    func testApprovedPatternCachePersistsAcrossStoreReload() async throws {
        let url = temporaryURL()
        let pattern = try approvedUtilityPattern()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: FakeSharedPatternService(patterns: [pattern])
        )
        store.load()

        await store.syncSharedPatterns()

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        reloaded.load()

        XCTAssertEqual(reloaded.state.approvedPatternCache, [pattern])
    }

    func testSyncGmailNowRequiresConnectedGmail() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: FakeGmailOAuthManager(result: .disconnected),
            gmailClient: FakeGmailClient(envelopes: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)

        await store.syncGmailNow()

        XCTAssertEqual(store.pendingReviewCount, 0)
        XCTAssertEqual(store.lastError, "Connect Gmail before scanning.")
    }

    func testGmailDiscoveryIncludesOrderPurchaseAndDeliveryLanguage() throws {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: "order-email",
            internalDate: date("2026-05-10T00:00:00Z"),
            senderDomain: "foodpanda.ph"
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: "foodpanda <contact@foodpanda.ph>",
            subject: "Your order has been delivered",
            receivedAt: date("2026-05-10T00:00:00Z"),
            snippet: "Thanks for your purchase"
        )

        let classification = KeywordFinanceEmailDiscoveryService().classify(candidate)

        guard case let .included(reasons) = classification else {
            return XCTFail("Expected order-like email to be included")
        }
        XCTAssertTrue(reasons.contains("order"))
    }

    func testGmailBodyDecoderKeepsHTMLOnlyReceiptsParseable() throws {
        let html = """
        <html><body>
        <h1>Your order receipt</h1>
        <p>Chicken rice PHP 180.00</p>
        <p>Delivery fee PHP 49.00</p>
        <strong>Order total PHP 229.00</strong>
        <p>Date: 2026-05-10</p>
        </body></html>
        """
        let part = GmailAPIClient.MessagePart(
            mimeType: "text/html",
            filename: nil,
            headers: nil,
            body: GmailAPIClient.MessageBody(data: base64URL(html)),
            parts: nil
        )

        let decoded = GmailMessageBodyDecoder.decodedBody(from: part)

        XCTAssertTrue(decoded.contains("Your order receipt"))
        XCTAssertTrue(decoded.contains("Order total PHP 229.00"))
        XCTAssertFalse(decoded.contains("<strong>"))
    }

    func testRecordCreationUsesHomeCurrencyByDefaultAndPreservesUSDOverride() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        store.createLocalAccount(password: "private", homeCurrency: .php)
        store.completeOnboarding(cadence: .monthly, currencyCode: "USD", remindersEnabled: false, acceptedPrivacy: true)

        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false)
        store.addExpense(
            name: "Online purchase",
            amountText: "10",
            date: Date(),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id),
            currencyCode: "USD"
        )

        XCTAssertEqual(store.state.preferences.currencyCode, "PHP")
        XCTAssertEqual(store.state.income.first?.amount.currencyCode, "PHP")
        XCTAssertEqual(store.state.expenses.first?.amount.currencyCode, "USD")
    }

    func testRefreshingExchangeRatesCachesBothDirectionsForForeignRecords() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        store.createLocalAccount(password: "private", homeCurrency: .php)
        store.addExpense(
            name: "Online purchase",
            amountText: "10",
            date: Date(),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id),
            currencyCode: "USD"
        )

        await store.refreshExchangeRatesIfNeeded()

        XCTAssertTrue(store.state.exchangeRateCache.rates.contains {
            $0.baseCurrencyCode == "USD" && $0.quoteCurrencyCode == "PHP"
        })
        XCTAssertTrue(store.state.exchangeRateCache.rates.contains {
            $0.baseCurrencyCode == "PHP" && $0.quoteCurrencyCode == "USD"
        })
    }

    func testPersistsOnboardingRecordsPaymentOverridesRemindersReviewQueueAndInsights() throws {
        let url = temporaryURL()
        let scheduler = CapturingReminderScheduler()
        let store = BudgetPalStore(storageURL: url, reminderScheduler: scheduler, requestsSystemNotifications: false)
        store.load()

        store.completeOnboarding(
            cadence: .payCycle(days: 14),
            currencyCode: "PHP",
            remindersEnabled: true,
            acceptedPrivacy: true
        )
        store.addIncome(name: "Salary", amountText: "5000", date: date("2026-05-01T00:00:00Z"), repeatsMonthly: true)
        store.addBill(
            name: "Rent",
            amountText: "1500",
            amountType: .fixed,
            spendingTreatment: .countsAsBill,
            dueDate: date("2026-05-05T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: store.billCategories.first?.id,
            reminderEnabled: true
        )
        store.addExpense(
            name: "Groceries",
            amountText: "250",
            date: date("2026-05-06T00:00:00Z"),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id)
        )
        let bill = try XCTUnwrap(store.state.bills.first)
        store.togglePaidState(for: bill.id, occurrenceDate: date("2026-05-05T00:00:00Z"))
        store.enqueueSampleScan()
        store.setAIParsingEnabled(true)
        store.setCloudSyncEnabled(true)

        let reloaded = BudgetPalStore(storageURL: url, reminderScheduler: CapturingReminderScheduler(), requestsSystemNotifications: false)
        reloaded.load()

        XCTAssertTrue(reloaded.state.onboarding.isComplete)
        XCTAssertEqual(reloaded.state.preferences.currencyCode, "PHP")
        XCTAssertEqual(reloaded.state.income.count, 1)
        XCTAssertEqual(reloaded.state.bills.count, 1)
        XCTAssertEqual(reloaded.state.expenses.count, 1)
        XCTAssertEqual(reloaded.state.paymentOverrides.count, 1)
        XCTAssertEqual(reloaded.state.reminderPreferences.count, 1)
        XCTAssertEqual(reloaded.pendingReviewCount, 1)
        XCTAssertTrue(reloaded.state.aiParsingSettings.isEnabled)
        XCTAssertTrue(reloaded.state.preferences.cloudSyncEnabled)
        XCTAssertTrue(scheduler.reconcileCallCount > 0)
    }

    func testUpdatingRecordsRecalculatesSafeToSpend() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false
        )
        store.load()
        store.completeOnboarding(cadence: .monthly, currencyCode: "USD", remindersEnabled: false, acceptedPrivacy: true)
        store.addIncome(name: "Pay", amountText: "1000", date: Date(), repeatsMonthly: false)
        store.addBill(
            name: "Internet",
            amountText: "100",
            amountType: .fixed,
            spendingTreatment: .countsAsBill,
            dueDate: Date(),
            isPaid: false,
            repeatsMonthly: false,
            categoryID: store.billCategories.first?.id,
            reminderEnabled: false
        )
        store.addExpense(
            name: "Cafe",
            amountText: "25",
            date: Date(),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id)
        )

        let income = try XCTUnwrap(store.state.income.first)
        let expense = try XCTUnwrap(store.state.expenses.first)
        store.updateIncome(id: income.id, name: "Pay", amountText: "1200", date: income.receivedDate, repeatsMonthly: false)
        store.updateExpense(
            id: expense.id,
            name: "Cafe",
            amountText: "50",
            date: expense.spentAt,
            categoryID: expense.categoryID
        )

        XCTAssertEqual(store.safeToSpend.periodIncome.amount, Decimal(1200))
        XCTAssertEqual(store.safeToSpend.periodExpenses.amount, Decimal(50))
        XCTAssertEqual(store.safeToSpend.safeToSpend.amount, Decimal(1050))
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("budgetpal-local.json")
    }

    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }

    private func isoDate(_ value: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: value)
    }

    private func base64URL(_ value: String) -> String {
        Data(value.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func gmailEnvelope(
        senderDomain: String = "market.example",
        sender: String = "receipts@market.example",
        subject: String = "Receipt",
        snippet: String = "Total charged $84.25",
        body: String
    ) throws -> GmailMessageEnvelope {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: UUID().uuidString,
            internalDate: date("2026-05-04T00:00:00Z"),
            senderDomain: senderDomain,
            subjectHash: "subject"
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: sender,
            subject: subject,
            receivedAt: date("2026-05-04T00:00:00Z"),
            snippet: snippet,
            discoveryReasons: ["test"]
        )
        return GmailMessageEnvelope(candidate: candidate, content: try EmailMessageContent(bodyText: body))
    }

    private func approvedUtilityPattern() throws -> ParserPattern {
        let date = date("2026-05-01T00:00:00Z")
        return try ParserPattern(
            match: ParserPatternMatch(
                provider: .gmail,
                senderDomain: "utility.example",
                subjectKeywords: ["statement"],
                bodyKeywords: ["amount payable"],
                countryCode: "PH",
                currencyCode: "PHP"
            ),
            extraction: ParserPatternExtraction(
                recordKind: .bill,
                amountLabel: "Amount payable",
                dateLabel: "Payment deadline",
                payeeFallback: "Utility Provider",
                categoryHint: "Utilities"
            ),
            source: .community,
            approvalState: .approved,
            confidence: 0.9,
            createdAt: date,
            updatedAt: date
        )
    }

    private func approvedExpensePattern() throws -> ParserPattern {
        let date = date("2026-05-01T00:00:00Z")
        return try ParserPattern(
            match: ParserPatternMatch(
                provider: .gmail,
                senderDomain: "market.example",
                subjectKeywords: ["receipt"],
                bodyKeywords: ["order total"],
                countryCode: "PH",
                currencyCode: "PHP"
            ),
            extraction: ParserPatternExtraction(
                recordKind: .expense,
                amountLabel: "Order total",
                dateLabel: "Date",
                payeeFallback: "Market",
                categoryHint: "Groceries"
            ),
            source: .community,
            approvalState: .approved,
            confidence: 0.9,
            createdAt: date,
            updatedAt: date
        )
    }
}

private final class CapturingReminderScheduler: BillReminderScheduling {
    var reconcileCallCount = 0

    func reconcile(bills: [Bill], preferences: [ReminderPreference], enabled: Bool) {
        reconcileCallCount += 1
    }
}

private final class MemoryCredentialStore: LocalCredentialStore, @unchecked Sendable {
    private var password: String?

    func savePassword(_ password: String) throws {
        self.password = password
    }

    func validatePassword(_ password: String) throws -> Bool {
        self.password == password
    }

    func deletePassword() throws {
        password = nil
    }
}

private struct StaticExchangeRateClient: ExchangeRateClient {
    func fetchRate(from baseCurrencyCode: String, to quoteCurrencyCode: String) async throws -> ExchangeRate {
        ExchangeRate(baseCurrencyCode: baseCurrencyCode, quoteCurrencyCode: quoteCurrencyCode, rate: 56)
    }
}

private final class FakeGmailClient: GmailClient {
    var envelopes: [GmailMessageEnvelope]
    var observedBoundaries: [EmailSyncBoundary] = []

    init(envelopes: [GmailMessageEnvelope]) {
        self.envelopes = envelopes
    }

    func fetchMessages(boundary: EmailSyncBoundary) async throws -> [GmailMessageEnvelope] {
        observedBoundaries.append(boundary)
        return envelopes
    }
}

@MainActor
private final class FakeGmailOAuthManager: GmailOAuthManaging {
    var result: OAuthConnectionState
    var connectCallCount = 0
    var lastConfiguration: GmailOAuthConfiguration?

    init(result: OAuthConnectionState) {
        self.result = result
    }

    func connectionState() async -> OAuthConnectionState {
        result
    }

    func connect(configuration: GmailOAuthConfiguration) async throws -> OAuthConnectionState {
        connectCallCount += 1
        lastConfiguration = configuration
        return result
    }

    func disconnect() async throws -> OAuthConnectionState {
        .disconnected
    }
}

private actor FakeSharedPatternService: SharedPatternService {
    private var patterns: [ParserPattern]
    private var submissions: [SanitizedPatternSubmission] = []

    init(patterns: [ParserPattern]) {
        self.patterns = patterns
    }

    func fetchApprovedPatterns(provider: EmailProviderKind, countryCode: String) async throws -> [ParserPattern] {
        patterns.filter {
            $0.approvalState == .approved &&
                $0.match.provider == provider &&
                ($0.match.countryCode == nil || $0.match.countryCode == countryCode)
        }
    }

    func submitPatternContribution(_ submission: SanitizedPatternSubmission) async throws {
        submissions.append(submission)
    }

    func submittedCount() -> Int {
        submissions.count
    }
}

private final class FakeAIEmailParsingClient: AIEmailParsingClient {
    var response: AIEmailParsingResponse
    private(set) var requests: [AIEmailParsingRequest] = []

    init(response: AIEmailParsingResponse) {
        self.response = response
    }

    func parse(_ request: AIEmailParsingRequest) async throws -> AIEmailParsingResponse {
        requests.append(request)
        return response
    }
}

private final class FakeAIAssistanceClient: AIAssistanceClient {
    var recordDraft = AIRecordDraft(kind: .expense)
    var categorySuggestion = AICategorySuggestion(categoryName: nil, confidence: 0)
    var recurringSuggestions: [AIRecurringSuggestion] = []
    var insightSummary = AIInsightSummary(text: "")

    private(set) var recordDraftRequests: [AIRecordDraftRequest] = []
    private(set) var categoryRequests: [AICategorySuggestionRequest] = []
    private(set) var recurringRequests: [AIRecurringSuggestionRequest] = []
    private(set) var insightRequests: [AIInsightSummaryRequest] = []

    func draftRecord(_ request: AIRecordDraftRequest) async throws -> AIRecordDraft {
        recordDraftRequests.append(request)
        return recordDraft
    }

    func suggestCategory(_ request: AICategorySuggestionRequest) async throws -> AICategorySuggestion {
        categoryRequests.append(request)
        return categorySuggestion
    }

    func suggestRecurringRecords(_ request: AIRecurringSuggestionRequest) async throws -> [AIRecurringSuggestion] {
        recurringRequests.append(request)
        return recurringSuggestions
    }

    func summarizeInsight(_ request: AIInsightSummaryRequest) async throws -> AIInsightSummary {
        insightRequests.append(request)
        return insightSummary
    }
}
