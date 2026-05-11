import XCTest
import BudgetPalCore
@testable import BudgetPalApp

@MainActor
final class BudgetPalStoreTests: XCTestCase {
    func testTemporaryGmailSyncBoundaryStartsAtBeginningOfMayForSmallEarlyScans() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )

        let boundary = store.temporaryGmailSyncBoundary

        XCTAssertEqual(isoDate(boundary.startDate), "2026-05-01")
        XCTAssertEqual(boundary.includedLabelIDs, ["INBOX"])
        XCTAssertEqual(boundary.excludedLabelIDs, ["TRASH", "SPAM"])
        XCTAssertEqual(boundary.providerQuery, "after:2026/5/1")
        XCTAssertEqual(boundary.maxMessages, 100)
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
            body: "Merchant: Neighborhood Market\nTotal charged: $84.25\nPurchase date: 2026-05-04"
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
            gmailClient: FakeGmailClient(envelopes: [envelope])
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertEqual(store.pendingReviewCount, 1)
        XCTAssertEqual(store.pendingReviewItems.first?.proposal.merchantOrPayee, "Neighborhood Market")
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

    private func gmailEnvelope(body: String) throws -> GmailMessageEnvelope {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: UUID().uuidString,
            internalDate: date("2026-05-04T00:00:00Z"),
            senderDomain: "market.example",
            subjectHash: "subject"
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: "receipts@market.example",
            subject: "Receipt",
            receivedAt: date("2026-05-04T00:00:00Z"),
            snippet: "Total charged $84.25",
            discoveryReasons: ["test"]
        )
        return GmailMessageEnvelope(candidate: candidate, content: try EmailMessageContent(bodyText: body))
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

private struct FakeGmailClient: GmailClient {
    var envelopes: [GmailMessageEnvelope]

    func fetchMessages(boundary: EmailSyncBoundary) async throws -> [GmailMessageEnvelope] {
        envelopes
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
