import BudgetPalCore
import Combine
import Foundation
import UserNotifications

struct BudgetPalLocalState: Codable, Equatable {
    var categories: [BudgetCategory]
    var budgetPeriod: BudgetPeriod
    var preferences: BudgetPreferences
    var onboarding: OnboardingState
    var income: [Income]
    var bills: [Bill]
    var expenses: [Expense]
    var paymentOverrides: [BillPaymentOverride]
    var reminderPreferences: [ReminderPreference]
    var reviewQueue: ProposedRecordReviewQueue
    var insightSettings: BudgetInsightSettings
    var reminderSuggestionDecisions: [ReminderSuggestionDecision]
    var gmailConnectionState: OAuthConnectionState
    var aiParsingSettings: AIEmailParsingSettings
    var cloudSyncStatus: CloudSyncStatusSummary
    var firebaseSignals: FirebaseLaunchSignalSink
    var localAccount: LocalAccountState
    var exchangeRateCache: ExchangeRateCache
    var approvedPatternCache: [ParserPattern]
    var pendingPatternContributionPrompts: [SanitizedPatternSubmission]
    var merchantWatchlist: [MerchantWatchlistEntry]
    var aiBetaAccess: AIBetaAccessState

    static func empty(calendar: Calendar = Calendar(identifier: .gregorian)) -> BudgetPalLocalState {
        let now = Date()
        let startComponents = calendar.dateComponents([.year, .month], from: now)
        let startDate = calendar.date(from: startComponents) ?? now
        let endDate = calendar.date(byAdding: .month, value: 1, to: startDate) ?? now.addingTimeInterval(30 * 24 * 60 * 60)
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"

        return BudgetPalLocalState(
            categories: (try? DefaultBudgetCategories.all()) ?? [],
            budgetPeriod: (try? BudgetPeriod(
                name: formatter.string(from: startDate),
                startDate: startDate,
                endDate: endDate
            )) ?? fallbackPeriod(now: now),
            preferences: .default,
            onboarding: OnboardingState(),
            income: [],
            bills: [],
            expenses: [],
            paymentOverrides: [],
            reminderPreferences: [],
            reviewQueue: ProposedRecordReviewQueue(),
            insightSettings: BudgetInsightSettings(),
            reminderSuggestionDecisions: [],
            gmailConnectionState: .disconnected,
            aiParsingSettings: AIEmailParsingSettings(),
            cloudSyncStatus: CloudSyncStatusSummary(state: .notConfigured),
            firebaseSignals: FirebaseLaunchSignalSink(),
            localAccount: LocalAccountState(),
            exchangeRateCache: ExchangeRateCache(),
            approvedPatternCache: [],
            pendingPatternContributionPrompts: [],
            merchantWatchlist: [],
            aiBetaAccess: AIBetaAccessState()
        )
    }

    private enum CodingKeys: String, CodingKey {
        case categories
        case budgetPeriod
        case preferences
        case onboarding
        case income
        case bills
        case expenses
        case paymentOverrides
        case reminderPreferences
        case reviewQueue
        case insightSettings
        case reminderSuggestionDecisions
        case gmailConnectionState
        case aiParsingSettings
        case cloudSyncStatus
        case firebaseSignals
        case localAccount
        case exchangeRateCache
        case approvedPatternCache
        case pendingPatternContributionPrompts
        case merchantWatchlist
        case aiBetaAccess
    }

    init(
        categories: [BudgetCategory],
        budgetPeriod: BudgetPeriod,
        preferences: BudgetPreferences,
        onboarding: OnboardingState,
        income: [Income],
        bills: [Bill],
        expenses: [Expense],
        paymentOverrides: [BillPaymentOverride],
        reminderPreferences: [ReminderPreference],
        reviewQueue: ProposedRecordReviewQueue,
        insightSettings: BudgetInsightSettings,
        reminderSuggestionDecisions: [ReminderSuggestionDecision],
        gmailConnectionState: OAuthConnectionState,
        aiParsingSettings: AIEmailParsingSettings,
        cloudSyncStatus: CloudSyncStatusSummary,
        firebaseSignals: FirebaseLaunchSignalSink,
        localAccount: LocalAccountState = LocalAccountState(),
        exchangeRateCache: ExchangeRateCache = ExchangeRateCache(),
        approvedPatternCache: [ParserPattern] = [],
        pendingPatternContributionPrompts: [SanitizedPatternSubmission] = [],
        merchantWatchlist: [MerchantWatchlistEntry] = [],
        aiBetaAccess: AIBetaAccessState = AIBetaAccessState()
    ) {
        self.categories = categories
        self.budgetPeriod = budgetPeriod
        self.preferences = preferences
        self.onboarding = onboarding
        self.income = income
        self.bills = bills
        self.expenses = expenses
        self.paymentOverrides = paymentOverrides
        self.reminderPreferences = reminderPreferences
        self.reviewQueue = reviewQueue
        self.insightSettings = insightSettings
        self.reminderSuggestionDecisions = reminderSuggestionDecisions
        self.gmailConnectionState = gmailConnectionState
        self.aiParsingSettings = aiParsingSettings
        self.cloudSyncStatus = cloudSyncStatus
        self.firebaseSignals = firebaseSignals
        self.localAccount = localAccount
        self.exchangeRateCache = exchangeRateCache
        self.approvedPatternCache = approvedPatternCache
        self.pendingPatternContributionPrompts = pendingPatternContributionPrompts
        self.merchantWatchlist = merchantWatchlist
        self.aiBetaAccess = aiBetaAccess
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.categories = try container.decode([BudgetCategory].self, forKey: .categories)
        self.budgetPeriod = try container.decode(BudgetPeriod.self, forKey: .budgetPeriod)
        self.preferences = try container.decodeIfPresent(BudgetPreferences.self, forKey: .preferences) ?? .default
        self.onboarding = try container.decodeIfPresent(OnboardingState.self, forKey: .onboarding) ?? OnboardingState()
        self.income = try container.decode([Income].self, forKey: .income)
        self.bills = try container.decode([Bill].self, forKey: .bills)
        self.expenses = try container.decode([Expense].self, forKey: .expenses)
        self.paymentOverrides = try container.decodeIfPresent([BillPaymentOverride].self, forKey: .paymentOverrides) ?? []
        self.reminderPreferences = try container.decodeIfPresent([ReminderPreference].self, forKey: .reminderPreferences) ?? []
        self.reviewQueue = try container.decodeIfPresent(ProposedRecordReviewQueue.self, forKey: .reviewQueue) ?? ProposedRecordReviewQueue()
        self.insightSettings = try container.decodeIfPresent(BudgetInsightSettings.self, forKey: .insightSettings) ?? BudgetInsightSettings()
        self.reminderSuggestionDecisions = try container.decodeIfPresent(
            [ReminderSuggestionDecision].self,
            forKey: .reminderSuggestionDecisions
        ) ?? []
        self.gmailConnectionState = try container.decodeIfPresent(OAuthConnectionState.self, forKey: .gmailConnectionState) ?? .disconnected
        self.aiParsingSettings = try container.decodeIfPresent(AIEmailParsingSettings.self, forKey: .aiParsingSettings) ?? AIEmailParsingSettings()
        self.cloudSyncStatus = try container.decodeIfPresent(CloudSyncStatusSummary.self, forKey: .cloudSyncStatus) ?? CloudSyncStatusSummary(state: .notConfigured)
        self.firebaseSignals = try container.decodeIfPresent(FirebaseLaunchSignalSink.self, forKey: .firebaseSignals) ?? FirebaseLaunchSignalSink()
        self.localAccount = try container.decodeIfPresent(LocalAccountState.self, forKey: .localAccount) ?? LocalAccountState()
        self.exchangeRateCache = try container.decodeIfPresent(ExchangeRateCache.self, forKey: .exchangeRateCache) ?? ExchangeRateCache()
        self.approvedPatternCache = try container.decodeIfPresent([ParserPattern].self, forKey: .approvedPatternCache) ?? []
        self.pendingPatternContributionPrompts = try container.decodeIfPresent(
            [SanitizedPatternSubmission].self,
            forKey: .pendingPatternContributionPrompts
        ) ?? []
        self.merchantWatchlist = try container.decodeIfPresent(
            [MerchantWatchlistEntry].self,
            forKey: .merchantWatchlist
        ) ?? []
        self.aiBetaAccess = try container.decodeIfPresent(AIBetaAccessState.self, forKey: .aiBetaAccess) ?? AIBetaAccessState()
    }

    private static func fallbackPeriod(now: Date) -> BudgetPeriod {
        (try? BudgetPeriod(
            name: "Current Period",
            startDate: now,
            endDate: now.addingTimeInterval(30 * 24 * 60 * 60)
        ))!
    }
}

protocol BillReminderScheduling {
    func reconcile(bills: [Bill], preferences: [ReminderPreference], enabled: Bool)
}

struct UserNotificationBillReminderScheduler: BillReminderScheduling {
    func reconcile(bills: [Bill], preferences: [ReminderPreference], enabled: Bool) {
        guard enabled else {
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
            return
        }

        let activePreferences = preferences.filter(\.isEnabled)
        for preference in activePreferences {
            guard let bill = bills.first(where: { $0.id == preference.billID }),
                  let triggerDate = Calendar.current.date(
                    byAdding: .day,
                    value: -preference.daysBeforeDue,
                    to: bill.dueDate
                  ) else { continue }

            var components = Calendar.current.dateComponents([.year, .month, .day], from: triggerDate)
            components.hour = preference.hour
            components.minute = preference.minute

            let content = UNMutableNotificationContent()
            content.title = "Bill reminder"
            content.body = "\(bill.name) is due soon."
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "bill-\(bill.id.uuidString)-\(preference.id.uuidString)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: bill.recurrence != nil)
            )
            UNUserNotificationCenter.current().add(request)
        }
    }
}

@MainActor
final class BudgetPalStore: ObservableObject {
    @Published private(set) var state: BudgetPalLocalState
    @Published private(set) var lastError: String?
    @Published private(set) var isGmailSyncing = false
    @Published private(set) var lastGmailSyncStatus: String?

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let explicitStorageURL: URL?
    private let reminderScheduler: BillReminderScheduling
    private let requestsSystemNotifications: Bool
    private let credentialStore: any LocalCredentialStore
    private let exchangeRateClient: any ExchangeRateClient
    private let gmailOAuthManager: any GmailOAuthManaging
    private let gmailClient: any GmailClient
    private let sharedPatternService: any SharedPatternService
    private let aiFeatureFlagClient: any AIBetaFeatureFlagClient
    private let aiParsingClient: any AIEmailParsingClient
    private let aiAssistanceClient: any AIAssistanceClient
    private let sessionDuration: TimeInterval

    init(
        storageURL: URL? = nil,
        reminderScheduler: BillReminderScheduling = UserNotificationBillReminderScheduler(),
        requestsSystemNotifications: Bool = true,
        credentialStore: any LocalCredentialStore = KeychainLocalCredentialStore(),
        exchangeRateClient: any ExchangeRateClient = FrankfurterExchangeRateClient(),
        gmailOAuthManager: any GmailOAuthManaging = NativeGmailOAuthManager(),
        gmailClient: any GmailClient = GmailAPIClient(),
        sharedPatternService: any SharedPatternService = HTTPSharedPatternService(baseURL: BudgetPalConfiguration.sharedPatternsBaseURL),
        aiFeatureFlagClient: any AIBetaFeatureFlagClient = HTTPAIBetaFeatureFlagClient(endpointURL: BudgetPalConfiguration.featureFlagsEndpointURL),
        aiParsingClient: any AIEmailParsingClient = HTTPAIEmailParsingClient(endpointURL: BudgetPalConfiguration.aiParsingEndpointURL),
        aiAssistanceClient: any AIAssistanceClient = HTTPAIAssistanceClient(endpointURL: BudgetPalConfiguration.aiAssistanceEndpointURL),
        sessionDuration: TimeInterval = 30 * 24 * 60 * 60
    ) {
        self.explicitStorageURL = storageURL
        self.reminderScheduler = reminderScheduler
        self.requestsSystemNotifications = requestsSystemNotifications
        self.credentialStore = credentialStore
        self.exchangeRateClient = exchangeRateClient
        self.gmailOAuthManager = gmailOAuthManager
        self.gmailClient = gmailClient
        self.sharedPatternService = sharedPatternService
        self.aiFeatureFlagClient = aiFeatureFlagClient
        self.aiParsingClient = aiParsingClient
        self.aiAssistanceClient = aiAssistanceClient
        self.sessionDuration = sessionDuration
        self.state = BudgetPalLocalState.empty()
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    var safeToSpend: SafeToSpendResult {
        SafeToSpendCalculator.calculate(
            income: state.income,
            bills: state.bills,
            expenses: state.expenses,
            period: state.budgetPeriod,
            today: Date(),
            paymentOverrides: state.paymentOverrides,
            currencyCode: state.preferences.currencyCode,
            exchangeRates: state.exchangeRateCache
        )
    }

    var hasLocalAccount: Bool {
        state.localAccount.isConfigured
    }

    var isUnlocked: Bool {
        state.localAccount.isUnlocked()
    }

    var supportedCurrencyCodes: [String] {
        SupportedCurrency.allCases.map(\.rawValue)
    }

    var homeCurrencyCode: String {
        state.localAccount.homeCurrencyCode
    }

    var hasAIBetaAccess: Bool {
        state.aiBetaAccess.flags.aiBetaEnabled
    }

    var canUseAI: Bool {
        state.aiParsingSettings.isEnabled && hasAIBetaAccess
    }

    var canUseAIParsing: Bool {
        canUseAI && state.aiBetaAccess.flags.aiParsingEnabled
    }

    var canUseAIAssist: Bool {
        canUseAI && state.aiBetaAccess.flags.aiAssistEnabled
    }

    var configuredAIParsingEndpointURL: URL? {
        (aiParsingClient as? HTTPAIEmailParsingClient)?.endpointURL
    }

    var configuredAIAssistanceEndpointURL: URL? {
        (aiAssistanceClient as? HTTPAIAssistanceClient)?.endpointURL
    }

    var temporaryGmailLastSyncCheckpoint: Date {
        // Temporary testing checkpoint: keep Gmail scans anchored at April 20, 2026.
        ISO8601DateFormatter().date(from: "2026-04-20T00:00:00Z")!
    }

    var temporaryGmailSyncBoundary: EmailSyncBoundary {
        // TODO: Temporary early-testing cap. Replace with last-successful-sync tracking.
        return try! EmailSyncBoundary(
            startDate: temporaryGmailLastSyncCheckpoint,
            endDate: Date(),
            includedLabelIDs: [],
            excludedLabelIDs: ["TRASH", "SPAM"],
            providerQuery: "after:2026/4/19",
            maxMessages: 500
        )
    }

    var expenseCategories: [BudgetCategory] {
        state.categories.filter { $0.kind == .expense }
    }

    var billCategories: [BudgetCategory] {
        state.categories.filter { $0.kind == .bill }
    }

    var pendingReviewItems: [ReviewQueueItem] {
        state.reviewQueue.items.filter { $0.proposal.reviewState == .pending }
    }

    var pendingReviewCount: Int {
        pendingReviewItems.count
    }

    var insights: [BudgetInsight] {
        AdvancedBudgetingInsightGenerator.generateInsights(
            income: state.income,
            bills: state.bills,
            expenses: state.expenses,
            categories: state.categories,
            context: BudgetInsightGenerationContext(
                currentPeriod: state.budgetPeriod,
                today: Date(),
                currencyCode: state.preferences.currencyCode,
                paymentOverrides: state.paymentOverrides
            ),
            settings: state.insightSettings
        )
    }

    func load() {
        let url = storageURL()
        guard FileManager.default.fileExists(atPath: url.path) else {
            save()
            return
        }

        do {
            let data = try Data(contentsOf: url)
            state = try decoder.decode(BudgetPalLocalState.self, from: data)
            lastError = nil
        } catch {
            lastError = "Could not load local budget data."
        }
    }

    func createLocalAccount(password: String, homeCurrency: SupportedCurrency) {
        guard !state.localAccount.isConfigured else {
            lastError = "Local account already exists."
            return
        }
        guard !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            lastError = "Enter a password to protect BudgetPal."
            return
        }

        do {
            try credentialStore.savePassword(password)
            state.localAccount = LocalAccountState(
                createdAt: Date(),
                homeCurrencyCode: homeCurrency.rawValue,
                sessionExpiresAt: Date().addingTimeInterval(sessionDuration)
            )
            state.preferences = try BudgetPreferences(
                cadence: state.preferences.cadence,
                currencyCode: homeCurrency.rawValue,
                remindersEnabled: state.preferences.remindersEnabled,
                aiParsingEnabled: false,
                cloudSyncEnabled: state.preferences.cloudSyncEnabled,
                gmailSyncEnabled: false
            )
            state.aiParsingSettings = AIEmailParsingSettings()
            save()
        } catch {
            lastError = "Could not create local account."
        }
    }

    func unlock(password: String) {
        guard state.localAccount.isConfigured else {
            lastError = "Create an account before unlocking."
            return
        }

        do {
            guard try credentialStore.validatePassword(password) else {
                lastError = "Password did not match."
                return
            }
            state.localAccount.sessionExpiresAt = Date().addingTimeInterval(sessionDuration)
            save()
        } catch {
            lastError = "Could not unlock BudgetPal."
        }
    }

    func lock() {
        state.localAccount.sessionExpiresAt = nil
        save()
    }

    func completeOnboarding(
        cadence: BudgetCadence,
        currencyCode: String,
        remindersEnabled: Bool,
        acceptedPrivacy: Bool
    ) {
        do {
            state.preferences = try BudgetPreferences(
                cadence: cadence,
                currencyCode: state.preferences.currencyCode,
                remindersEnabled: remindersEnabled,
                aiParsingEnabled: state.preferences.aiParsingEnabled,
                cloudSyncEnabled: state.preferences.cloudSyncEnabled,
                gmailSyncEnabled: state.preferences.gmailSyncEnabled
            )
            state.onboarding = OnboardingState(
                completedAt: Date(),
                acceptedLocalFirstPrivacy: acceptedPrivacy,
                notificationPermissionPrompted: remindersEnabled
            )
            if remindersEnabled && requestsSystemNotifications {
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
            }
            reconcileReminders()
            save()
        } catch {
            lastError = "Could not save onboarding choices."
        }
    }

    func addIncome(name: String, amountText: String, date: Date, repeatsMonthly: Bool, currencyCode: String? = nil) {
        do {
            let income = try Income(
                name: name,
                amount: try money(from: amountText, currencyCode: currencyCode),
                receivedDate: date,
                recurrence: repeatsMonthly ? try RecurrenceRule(frequency: .monthly) : nil,
                categoryID: state.categories.first { $0.kind == .income }?.id
            )
            state.income.append(income)
            save()
        } catch {
            lastError = "Could not save income."
        }
    }

    func updateIncome(id: UUID, name: String, amountText: String, date: Date, repeatsMonthly: Bool, currencyCode: String? = nil) {
        guard let index = state.income.firstIndex(where: { $0.id == id }) else { return }
        do {
            state.income[index] = try Income(
                id: id,
                name: name,
                amount: try money(from: amountText, currencyCode: currencyCode),
                receivedDate: date,
                recurrence: repeatsMonthly ? try RecurrenceRule(frequency: .monthly) : nil,
                categoryID: state.income[index].categoryID
            )
            save()
        } catch {
            lastError = "Could not update income."
        }
    }

    func addBill(
        name: String,
        amountText: String,
        amountType: BillAmountType,
        spendingTreatment: BillSpendingTreatment,
        dueDate: Date,
        isPaid: Bool,
        repeatsMonthly: Bool,
        categoryID: UUID?,
        reminderEnabled: Bool,
        currencyCode: String? = nil
    ) {
        do {
            let bill = try Bill(
                name: name,
                amount: try money(from: amountText, currencyCode: currencyCode),
                amountType: amountType,
                spendingTreatment: spendingTreatment,
                dueDate: dueDate,
                paymentState: isPaid ? .paid(on: dueDate) : .unpaid,
                recurrence: repeatsMonthly ? try RecurrenceRule(frequency: .monthly) : nil,
                categoryID: categoryID ?? state.categories.first { $0.kind == .bill }?.id
            )
            state.bills.append(bill)
            if reminderEnabled {
                state.reminderPreferences.append(try ReminderPreference(billID: bill.id))
            }
            reconcileReminders()
            save()
        } catch {
            lastError = "Could not save bill."
        }
    }

    func updateBill(
        id: UUID,
        name: String,
        amountText: String,
        amountType: BillAmountType,
        spendingTreatment: BillSpendingTreatment,
        dueDate: Date,
        isPaid: Bool,
        repeatsMonthly: Bool,
        categoryID: UUID?,
        reminderEnabled: Bool,
        currencyCode: String? = nil
    ) {
        guard let index = state.bills.firstIndex(where: { $0.id == id }) else { return }
        do {
            state.bills[index] = try Bill(
                id: id,
                name: name,
                amount: try money(from: amountText, currencyCode: currencyCode),
                amountType: amountType,
                spendingTreatment: spendingTreatment,
                dueDate: dueDate,
                paymentState: isPaid ? .paid(on: dueDate) : .unpaid,
                recurrence: repeatsMonthly ? try RecurrenceRule(frequency: .monthly) : nil,
                categoryID: categoryID
            )
            setReminderEnabled(reminderEnabled, for: id)
            reconcileReminders()
            save()
        } catch {
            lastError = "Could not update bill."
        }
    }

    func addExpense(name: String, amountText: String, date: Date, categoryID: UUID, currencyCode: String? = nil) {
        do {
            let expense = try Expense(
                name: name,
                amount: try money(from: amountText, currencyCode: currencyCode),
                spentAt: date,
                categoryID: categoryID
            )
            state.expenses.append(expense)
            save()
        } catch {
            lastError = "Could not save expense."
        }
    }

    func updateExpense(id: UUID, name: String, amountText: String, date: Date, categoryID: UUID, currencyCode: String? = nil) {
        guard let index = state.expenses.firstIndex(where: { $0.id == id }) else { return }
        do {
            state.expenses[index] = try Expense(
                id: id,
                name: name,
                amount: try money(from: amountText, currencyCode: currencyCode),
                spentAt: date,
                categoryID: categoryID
            )
            save()
        } catch {
            lastError = "Could not update expense."
        }
    }

    func draftRecordFromText(_ text: String, preferredKind: ProposedRecordKind?) async -> AIRecordDraft? {
        guard canUseAIAssist else {
            lastError = aiAccessErrorMessage
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        do {
            let categories: [BudgetCategory]
            switch preferredKind {
            case .bill:
                categories = billCategories
            case .expense:
                categories = expenseCategories
            default:
                categories = state.categories
            }
            let draft = try await aiAssistanceClient.draftRecord(AIRecordDraftRequest(
                text: trimmed,
                preferredKind: preferredKind,
                currencyCode: homeCurrencyCode,
                categoryNames: categories.map(\.name),
                identityToken: state.aiBetaAccess.identity?.identityToken
            ))
            lastError = nil
            return sanitizedDraft(draft, referenceDate: Date())
        } catch {
            lastError = "Could not draft record with AI."
            return nil
        }
    }

    private func sanitizedDraft(_ draft: AIRecordDraft, referenceDate: Date) -> AIRecordDraft {
        var sanitized = draft
        if let draftDate = draft.date,
           !isReasonableAIDraftDate(draftDate, kind: draft.kind, referenceDate: referenceDate) {
            sanitized.date = nil
        }
        if sanitized.kind == .bill, sanitized.amount != nil {
            sanitized.billAmountType = .fixed
            sanitized.billSpendingTreatment = .countsAsBill
        }
        return sanitized
    }

    private func isReasonableAIDraftDate(_ date: Date, kind: ProposedRecordKind, referenceDate: Date) -> Bool {
        let calendar = Calendar.current
        switch kind {
        case .bill:
            let currentMonthStart = calendar.date(
                from: calendar.dateComponents([.year, .month], from: referenceDate)
            ) ?? referenceDate
            let latestDueDate = calendar.date(byAdding: .month, value: 18, to: currentMonthStart) ?? referenceDate
            return date >= currentMonthStart && date <= latestDueDate
        case .income, .expense:
            let earliest = calendar.date(byAdding: .year, value: -2, to: referenceDate) ?? referenceDate
            let latest = calendar.date(byAdding: .year, value: 1, to: referenceDate) ?? referenceDate
            return date >= earliest && date <= latest
        case .payment, .refund:
            return false
        }
    }

    func suggestExpenseCategory(name: String, amountText: String, currencyCode: String) async -> UUID? {
        guard canUseAIAssist else {
            lastError = aiAccessErrorMessage
            return nil
        }
        do {
            let amount = Decimal(string: amountText).flatMap { value in
                value > 0 ? Money(amount: value, currencyCode: currencyCode) : nil
            }
            let suggestion = try await aiAssistanceClient.suggestCategory(AICategorySuggestionRequest(
                expenseName: name,
                amount: amount,
                categoryNames: expenseCategories.map(\.name),
                identityToken: state.aiBetaAccess.identity?.identityToken
            ))
            guard let categoryName = suggestion.categoryName,
                  let category = expenseCategories.first(where: { $0.name.caseInsensitiveCompare(categoryName) == .orderedSame }) else {
                return nil
            }
            lastError = nil
            return category.id
        } catch {
            lastError = "Could not suggest an expense category."
            return nil
        }
    }

    func recurringSuggestionsFromTrustedRecords() async -> [AIRecurringSuggestion] {
        guard canUseAIAssist else {
            lastError = aiAccessErrorMessage
            return []
        }
        let summaries =
            state.income.map { AITrustedRecordSummary(id: $0.id, kind: .income, name: $0.name, amount: $0.amount, date: $0.receivedDate) } +
            state.bills.map { AITrustedRecordSummary(id: $0.id, kind: .bill, name: $0.name, amount: $0.amount, date: $0.dueDate) } +
            state.expenses.map { AITrustedRecordSummary(id: $0.id, kind: .expense, name: $0.name, amount: $0.amount, date: $0.spentAt) }
        do {
            let suggestions = try await aiAssistanceClient.suggestRecurringRecords(AIRecurringSuggestionRequest(
                records: summaries,
                identityToken: state.aiBetaAccess.identity?.identityToken
            ))
            lastError = nil
            return suggestions
        } catch {
            lastError = "Could not suggest recurring records."
            return []
        }
    }

    func summarizeInsightWithAI(_ insight: BudgetInsight) async -> AIInsightSummary? {
        guard canUseAIAssist else {
            lastError = aiAccessErrorMessage
            return nil
        }
        do {
            let summary = try await aiAssistanceClient.summarizeInsight(AIInsightSummaryRequest(
                title: insight.title,
                summary: insight.summary,
                explanation: insight.detail.explanation,
                calculationInputs: insight.detail.calculationInputs,
                sourceRecordNames: insight.detail.sourceRecords.map(\.displayName),
                identityToken: state.aiBetaAccess.identity?.identityToken
            ))
            lastError = nil
            return summary
        } catch {
            lastError = "Could not explain this insight with AI."
            return nil
        }
    }

    func addCategory(name: String, kind: CategoryKind) {
        do {
            state.categories.append(try BudgetCategory(name: name, kind: kind))
            save()
        } catch {
            lastError = "Could not save category."
        }
    }

    func deleteCategory(id: UUID) {
        state.categories.removeAll { $0.id == id }
        save()
    }

    func confirmProposal(
        _ proposalID: UUID,
        name: String,
        amountText: String,
        date: Date,
        categoryID: UUID?,
        currencyCode: String? = nil,
        spendingTreatment: BillSpendingTreatment? = nil
    ) {
        guard let item = state.reviewQueue.items.first(where: { $0.id == proposalID }) else {
            lastError = "Could not confirm proposal."
            return
        }

        do {
            let trusted = try state.reviewQueue.confirm(
                proposalID: proposalID,
                input: ProposedRecordConfirmationInput(
                    name: name,
                    amount: try money(from: amountText, currencyCode: currencyCode),
                    date: date,
                    categoryID: categoryID ?? self.categoryID(for: item.proposal),
                    paymentState: item.proposal.paymentState,
                    billAmountType: item.proposal.billAmountType,
                    billSpendingTreatment: spendingTreatment ?? item.proposal.billSpendingTreatment
                )
            )
            save(trusted)
            if let proposal = state.reviewQueue.items.first(where: { $0.id == proposalID })?.proposal,
               let submission = try? ParserPatternEngine.contributionCandidate(from: proposal) {
                state.pendingPatternContributionPrompts.removeAll { $0.pattern.match.senderDomain == submission.pattern.match.senderDomain }
                state.pendingPatternContributionPrompts.append(submission)
            }
            save()
        } catch {
            lastError = "Could not confirm proposal."
        }
    }

    func rejectProposal(_ proposalID: UUID) {
        do {
            try state.reviewQueue.reject(proposalID: proposalID)
            save()
        } catch {
            lastError = "Could not reject proposal."
        }
    }

    func deferProposal(_ proposalID: UUID) {
        do {
            try state.reviewQueue.deferProposal(proposalID: proposalID, until: nil)
            save()
        } catch {
            lastError = "Could not defer proposal."
        }
    }

    func mergeProposal(_ proposalID: UUID, into targetID: UUID) {
        do {
            try state.reviewQueue.merge(proposalID: proposalID, into: targetID)
            save()
        } catch {
            lastError = "Could not merge proposal."
        }
    }

    func enqueueSampleScan() {
        do {
            let source = try EmailMessageSourceReference(
                provider: .gmail,
                accountIdentifierHash: "sample_account",
                messageID: UUID().uuidString,
                internalDate: Date(),
                senderDomain: "billing.example",
                subjectHash: "sample"
            )
            let candidate = FinanceEmailCandidate(
                source: source,
                sender: "billing@example.com",
                subject: "Receipt for Grocery Market",
                receivedAt: Date(),
                snippet: "Total $42.15 merchant: Grocery Market",
                discoveryReasons: ["sample_finance_keyword"]
            )
            let content = try EmailMessageContent(bodyText: "Receipt\nmerchant: Grocery Market\nTotal $42.15\nDate: 2026-05-08")
            let proposal = try DeterministicEmailParser.parse(candidate: candidate, content: content)
            _ = try state.reviewQueue.enqueue(proposal)
            save()
        } catch {
            lastError = "Could not create sample scan."
        }
    }

    func syncGmailNow() async {
        guard state.preferences.gmailSyncEnabled else {
            lastError = "Enable Gmail sync before scanning."
            lastGmailSyncStatus = nil
            return
        }
        guard case .connected = state.gmailConnectionState else {
            lastError = "Connect Gmail before scanning."
            lastGmailSyncStatus = nil
            return
        }
        guard !isGmailSyncing else { return }

        isGmailSyncing = true
        lastError = nil
        lastGmailSyncStatus = "Checking Gmail..."
        defer { isGmailSyncing = false }
        do {
            await syncSharedPatterns()
            let pipeline = DeterministicEmailSyncPipeline(
                gmailClient: gmailClient,
                discoveryService: KeywordFinanceEmailDiscoveryService(),
                parserPatterns: state.approvedPatternCache
            )
            let report = try await pipeline.scanWithReport(boundary: temporaryGmailSyncBoundary)
            var aiReport = GmailAIWatchlistReport()
            let aiProposals = await aiFallbackProposals(
                from: report.aiFallbackEnvelopes,
                report: &aiReport
            )
            let proposals = report.proposals + aiProposals
            for proposal in proposals {
                _ = try state.reviewQueue.enqueue(proposal)
            }
            if proposals.isEmpty {
                if report.fetchedMessages == 0 {
                    lastGmailSyncStatus = "Gmail returned 0 messages since April 20."
                } else if report.includedCandidates == 0 {
                    lastGmailSyncStatus = "Scanned \(report.fetchedMessages) Gmail messages; none matched finance keywords."
                } else if report.skippedMissingAmount > 0 {
                    lastGmailSyncStatus = "Scanned \(report.fetchedMessages) Gmail messages; bill-like matches were missing an amount or due date in the email body."
                } else if report.skippedNonBill > 0 {
                    lastGmailSyncStatus = "Scanned \(report.fetchedMessages) Gmail messages; non-bill matches were ignored."
                } else {
                    lastGmailSyncStatus = "Scanned \(report.fetchedMessages) Gmail messages; no new bill proposals."
                }
            } else {
                lastGmailSyncStatus = "Found \(proposals.count) proposed record\(proposals.count == 1 ? "" : "s") from \(report.fetchedMessages) Gmail message\(report.fetchedMessages == 1 ? "" : "s")."
                lastError = nil
            }
            if let detail = aiReport.statusDetail {
                lastGmailSyncStatus = [lastGmailSyncStatus, detail].compactMap { $0 }.joined(separator: " ")
            }
            save()
        } catch OAuthConnectionFailure.expiredToken {
            state.gmailConnectionState = .failed(.expiredToken)
            lastGmailSyncStatus = nil
            lastError = "Gmail token expired. Reconnect Gmail in Settings."
            save()
        } catch BudgetPalServiceError.gmailNotConnected {
            state.gmailConnectionState = .disconnected
            lastGmailSyncStatus = nil
            lastError = "Gmail token is missing. Reconnect Gmail in Settings."
            save()
        } catch {
            lastGmailSyncStatus = nil
            lastError = "Could not sync Gmail."
            save()
        }
    }

    private struct GmailAIWatchlistReport {
        var parsed = 0
        var added = 0
        var skippedDuplicates = 0
        var skippedUnparseable = 0
        var skippedDisabled = 0

        var statusDetail: String? {
            let parts = [
                parsed > 0 ? "AI checked \(parsed) watched merchant email\(parsed == 1 ? "" : "s")." : nil,
                added > 0 ? "AI added \(added)." : nil,
                skippedDuplicates > 0 ? "Skipped \(skippedDuplicates) duplicate\(skippedDuplicates == 1 ? "" : "s")." : nil,
                skippedUnparseable > 0 ? "Skipped \(skippedUnparseable) unparseable." : nil,
                skippedDisabled > 0 ? "Skipped \(skippedDisabled) watched merchant email\(skippedDisabled == 1 ? "" : "s") because AI beta access is disabled." : nil
            ].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }
    }

    private func aiFallbackProposals(
        from envelopes: [GmailMessageEnvelope],
        report: inout GmailAIWatchlistReport
    ) async -> [ProposedFinancialRecord] {
        var proposals: [ProposedFinancialRecord] = []
        for envelope in envelopes {
            guard let watchlistEntry = watchedMerchant(for: envelope.candidate.source.senderDomain) else {
                continue
            }
            guard canUseAIParsing else {
                report.skippedDisabled += 1
                continue
            }
            report.parsed += 1
            do {
                let response = try await aiParsingClient.parse(aiEmailParsingRequest(
                    for: envelope,
                    watchlistEntry: watchlistEntry
                ))
                guard let proposal = try validatedAIProposal(
                    response,
                    source: envelope.candidate.source,
                    watchlistEntry: watchlistEntry
                ) else {
                    report.skippedUnparseable += 1
                    continue
                }
                if isDuplicateAIProposal(proposal, pendingNewProposals: proposals) {
                    report.skippedDuplicates += 1
                    continue
                }
                proposals.append(proposal)
                report.added += 1
            } catch {
                report.skippedUnparseable += 1
            }
        }
        return proposals
    }

    private func aiEmailParsingRequest(
        for envelope: GmailMessageEnvelope,
        watchlistEntry: MerchantWatchlistEntry
    ) -> AIEmailParsingRequest {
        let defaultCategoryName = state.categories.first { $0.id == watchlistEntry.defaultCategoryID }?.name
        return AIEmailParsingRequest(
            source: envelope.candidate.source,
            senderDomain: envelope.candidate.source.senderDomain,
            subjectExcerpt: String(envelope.candidate.subject.prefix(240)),
            snippetExcerpt: envelope.candidate.snippet.map { String($0.prefix(240)) },
            bodyExcerpt: String(envelope.content.bodyText.prefix(4000)),
            deterministicKindHint: nil,
            matchedBillContext: nil,
            watchedMerchantContext: AIEmailParsingRequest.WatchedMerchantContext(
                displayName: watchlistEntry.displayName,
                defaultCategoryName: defaultCategoryName,
                allowedRecordKinds: watchlistEntry.allowedRecordKinds,
                currencyCode: homeCurrencyCode,
                categoryNames: state.categories.map(\.name)
            ),
            identityToken: state.aiBetaAccess.identity?.identityToken
        )
    }

    private func validatedAIProposal(
        _ response: AIEmailParsingResponse,
        source: EmailMessageSourceReference,
        watchlistEntry: MerchantWatchlistEntry
    ) throws -> ProposedFinancialRecord? {
        guard watchlistEntry.allowedRecordKinds.contains(response.kind),
              response.kind == .expense || response.kind == .bill,
              response.amount != nil,
              response.merchantOrPayee?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
              response.occurredAt != nil || response.dueDate != nil,
              response.confidence.score >= 0.7 else {
            return nil
        }

        var proposal = try response.proposedRecord(source: source)
        if proposal.kind == .expense {
            let defaultCategoryName = state.categories.first { $0.id == watchlistEntry.defaultCategoryID }?.name
            proposal.categoryHint = proposal.categoryHint ?? defaultCategoryName
            proposal.paymentState = nil
            proposal.billAmountType = nil
            proposal.billSpendingTreatment = nil
        } else if proposal.kind == .bill {
            proposal.paymentState = proposal.paymentState ?? .unpaid
            proposal.billAmountType = proposal.billAmountType ?? .variableEstimate
            proposal.billSpendingTreatment = proposal.billSpendingTreatment ?? .countsAsBill
        }
        return proposal
    }

    private func watchedMerchant(for senderDomain: String?) -> MerchantWatchlistEntry? {
        guard let senderDomain = senderDomain?.lowercased() else { return nil }
        return state.merchantWatchlist.first { entry in
            entry.isEnabled &&
                (senderDomain == entry.senderDomain || senderDomain.hasSuffix(".\(entry.senderDomain)"))
        }
    }

    private func isDuplicateAIProposal(
        _ proposal: ProposedFinancialRecord,
        pendingNewProposals: [ProposedFinancialRecord]
    ) -> Bool {
        if state.reviewQueue.confirmedSourceFingerprints.contains(proposal.source.stableMessageFingerprint) {
            return true
        }

        let pending = state.reviewQueue.items
            .filter { $0.proposal.reviewState == .pending }
            .map(\.proposal) + pendingNewProposals
        if pending.contains(where: { aiDuplicate($0, proposal) }) {
            return true
        }

        switch proposal.kind {
        case .expense:
            return state.expenses.contains { expense in
                trustedDuplicate(
                    kind: .expense,
                    name: expense.name,
                    amount: expense.amount,
                    date: expense.spentAt,
                    proposal: proposal
                )
            }
        case .bill:
            return state.bills.contains { bill in
                trustedDuplicate(
                    kind: .bill,
                    name: bill.name,
                    amount: bill.amount,
                    date: bill.dueDate,
                    proposal: proposal
                )
            }
        case .income, .payment, .refund:
            return true
        }
    }

    private func aiDuplicate(_ existing: ProposedFinancialRecord, _ candidate: ProposedFinancialRecord) -> Bool {
        guard existing.kind == candidate.kind,
              existing.source.senderDomain == candidate.source.senderDomain else {
            return false
        }
        if let reference = candidate.transactionReference,
           let existingReference = existing.transactionReference,
           !reference.isEmpty,
           reference == existingReference {
            return true
        }
        guard let existingAmount = existing.amount,
              let candidateAmount = candidate.amount,
              existingAmount == candidateAmount,
              normalizedMerchant(existing.merchantOrPayee) == normalizedMerchant(candidate.merchantOrPayee),
              let existingDate = existing.occurredAt ?? existing.dueDate,
              let candidateDate = candidate.occurredAt ?? candidate.dueDate else {
            return false
        }
        return abs(existingDate.timeIntervalSince(candidateDate)) <= 48 * 60 * 60
    }

    private func trustedDuplicate(
        kind: ProposedRecordKind,
        name: String,
        amount: Money,
        date: Date,
        proposal: ProposedFinancialRecord
    ) -> Bool {
        guard proposal.kind == kind,
              proposal.amount == amount,
              normalizedMerchant(proposal.merchantOrPayee) == normalizedMerchant(name),
              let proposalDate = proposal.occurredAt ?? proposal.dueDate else {
            return false
        }
        return abs(date.timeIntervalSince(proposalDate)) <= 48 * 60 * 60
    }

    private func normalizedMerchant(_ value: String?) -> String {
        (value ?? "")
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "", options: .regularExpression)
    }

    func syncSharedPatterns(countryCode: String = "PH") async {
        do {
            state.approvedPatternCache = try await sharedPatternService.fetchApprovedPatterns(
                provider: .gmail,
                countryCode: countryCode
            )
            save()
        } catch {
            lastError = "Could not sync shared parser patterns."
        }
    }

    func submitPatternContribution(_ submissionID: UUID) async {
        guard let submission = state.pendingPatternContributionPrompts.first(where: { $0.id == submissionID }) else {
            lastError = nil
            return
        }
        do {
            try await sharedPatternService.submitPatternContribution(submission)
            addLocalPattern(from: submission.pattern)
            state.pendingPatternContributionPrompts.removeAll { $0.id == submissionID }
            lastError = nil
            save()
        } catch {
            lastError = "Could not submit parser pattern contribution."
        }
    }

    private func addLocalPattern(from pattern: ParserPattern) {
        guard let localPattern = try? ParserPattern(
            id: pattern.id,
            version: pattern.version,
            match: pattern.match,
            extraction: pattern.extraction,
            source: .local,
            approvalState: .local,
            confidence: pattern.confidence,
            createdAt: pattern.createdAt,
            updatedAt: Date()
        ) else {
            return
        }
        state.approvedPatternCache.removeAll { existing in
            existing.match.provider == localPattern.match.provider &&
                existing.match.senderDomain == localPattern.match.senderDomain &&
                existing.extraction.recordKind == localPattern.extraction.recordKind
        }
        state.approvedPatternCache.append(localPattern)
    }

    func dismissPatternContribution(_ submissionID: UUID) {
        state.pendingPatternContributionPrompts.removeAll { $0.id == submissionID }
        lastError = nil
        save()
    }

    func addMerchantWatchlistEntry(
        senderDomain: String,
        displayName: String,
        defaultCategoryID: UUID,
        allowedRecordKinds: [ProposedRecordKind],
        isEnabled: Bool
    ) {
        do {
            let entry = try MerchantWatchlistEntry(
                senderDomain: senderDomain,
                displayName: displayName,
                defaultCategoryID: defaultCategoryID,
                allowedRecordKinds: allowedRecordKinds,
                isEnabled: isEnabled
            )
            state.merchantWatchlist.removeAll { $0.senderDomain == entry.senderDomain }
            state.merchantWatchlist.append(entry)
            state.merchantWatchlist.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            lastError = nil
            save()
        } catch {
            lastError = "Could not save watched merchant."
        }
    }

    func updateMerchantWatchlistEntry(
        id: UUID,
        senderDomain: String,
        displayName: String,
        defaultCategoryID: UUID,
        allowedRecordKinds: [ProposedRecordKind],
        isEnabled: Bool
    ) {
        guard let index = state.merchantWatchlist.firstIndex(where: { $0.id == id }) else { return }
        do {
            let existing = state.merchantWatchlist[index]
            state.merchantWatchlist[index] = try MerchantWatchlistEntry(
                id: id,
                senderDomain: senderDomain,
                displayName: displayName,
                defaultCategoryID: defaultCategoryID,
                allowedRecordKinds: allowedRecordKinds,
                isEnabled: isEnabled,
                createdAt: existing.createdAt,
                updatedAt: Date()
            )
            state.merchantWatchlist.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            lastError = nil
            save()
        } catch {
            lastError = "Could not update watched merchant."
        }
    }

    func deleteMerchantWatchlistEntries(at offsets: IndexSet) {
        state.merchantWatchlist.removeOffsets(offsets)
        save()
    }

    func deleteIncome(at offsets: IndexSet) {
        state.income.removeOffsets(offsets)
        save()
    }

    func deleteBills(at offsets: IndexSet) {
        let ids = offsets.map { state.bills[$0].id }
        state.bills.removeOffsets(offsets)
        state.paymentOverrides.removeAll { ids.contains($0.billID) }
        state.reminderPreferences.removeAll { ids.contains($0.billID) }
        reconcileReminders()
        save()
    }

    func deleteExpenses(at offsets: IndexSet) {
        state.expenses.removeOffsets(offsets)
        save()
    }

    func togglePaidState(for billID: UUID, occurrenceDate: Date) {
        guard let bill = state.bills.first(where: { $0.id == billID }) else { return }
        let key = BillPaymentOverride.key(billID: billID, occurrenceDate: occurrenceDate)
        let current = state.paymentOverrides.first(where: { $0.id == key })?.paymentState ?? bill.paymentState
        let next: PaymentState
        switch current {
        case .unpaid:
            next = .paid(on: Date())
        case .paid:
            next = .unpaid
        }

        let override = BillPaymentOverride(
            billID: billID,
            occurrenceDate: occurrenceDate,
            paymentState: next
        )
        state.paymentOverrides.removeAll { $0.id == key }
        state.paymentOverrides.append(override)
        save()
    }

    func setAIParsingEnabled(_ enabled: Bool) {
        setOpenAIAutomationsEnabled(enabled)
    }

    func setOpenAIAutomationsEnabled(_ enabled: Bool) {
        guard !enabled || hasAIBetaAccess else {
            state.aiParsingSettings.isEnabled = false
            state.aiParsingSettings.userConsentedAt = nil
            state.aiParsingSettings.endpointURL = nil
            lastError = aiAccessErrorMessage
            save()
            return
        }
        state.aiParsingSettings.isEnabled = enabled
        state.aiParsingSettings.userConsentedAt = enabled ? Date() : nil
        state.aiParsingSettings.endpointURL = enabled ? BudgetPalConfiguration.aiAssistanceEndpointURL : nil
        do {
            state.preferences = try BudgetPreferences(
                cadence: state.preferences.cadence,
                currencyCode: state.preferences.currencyCode,
                remindersEnabled: state.preferences.remindersEnabled,
                aiParsingEnabled: enabled,
                cloudSyncEnabled: state.preferences.cloudSyncEnabled,
                gmailSyncEnabled: state.preferences.gmailSyncEnabled
            )
        } catch {
            lastError = "Could not update AI parsing setting."
        }
        save()
    }

    func completeAIBetaSignIn(appleUserID: String, identityToken: String, email: String? = nil) async {
        state.aiBetaAccess.identity = AIBetaIdentity(
            appleUserID: appleUserID,
            identityToken: identityToken,
            email: email
        )
        save()
        await refreshAIBetaFeatureFlags()
    }

    func refreshAIBetaFeatureFlags() async {
        do {
            let flags = try await aiFeatureFlagClient.fetchFeatureFlags(
                identityToken: state.aiBetaAccess.identity?.identityToken
            )
            state.aiBetaAccess.flags = flags
            state.aiBetaAccess.lastCheckedAt = Date()
            if !flags.aiBetaEnabled {
                state.aiParsingSettings.isEnabled = false
                state.aiParsingSettings.userConsentedAt = nil
                state.aiParsingSettings.endpointURL = nil
            }
            lastError = nil
            save()
        } catch {
            state.aiBetaAccess.flags = AIBetaFeatureFlags(reason: "feature_flags_unavailable")
            state.aiBetaAccess.lastCheckedAt = Date()
            state.aiParsingSettings.isEnabled = false
            state.aiParsingSettings.userConsentedAt = nil
            state.aiParsingSettings.endpointURL = nil
            save()
            lastError = "Could not refresh AI beta access."
        }
    }

    func signOutAIBeta() {
        state.aiBetaAccess = AIBetaAccessState()
        state.aiParsingSettings.isEnabled = false
        state.aiParsingSettings.userConsentedAt = nil
        state.aiParsingSettings.endpointURL = nil
        save()
    }

    func applyAIBetaFeatureFlags(_ flags: AIBetaFeatureFlags) {
        state.aiBetaAccess.flags = flags
        state.aiBetaAccess.lastCheckedAt = Date()
        if !flags.aiBetaEnabled {
            state.aiParsingSettings.isEnabled = false
            state.aiParsingSettings.userConsentedAt = nil
            state.aiParsingSettings.endpointURL = nil
        }
        save()
    }

    private var aiAccessErrorMessage: String {
        if !hasAIBetaAccess {
            return "AI beta access is invite-only."
        }
        return "Enable OpenAI automations before using AI assistance."
    }

    func disconnectGmail() {
        Task {
            await disconnectGmail()
        }
    }

    func markGmailNeedsConfiguration() {
        state.gmailConnectionState = .failed(.missingRequiredScope)
        save()
    }

    func connectGmail() async {
        guard state.preferences.gmailSyncEnabled else {
            lastError = "Enable Gmail sync before connecting."
            return
        }

        state.gmailConnectionState = .connecting
        save()
        do {
            let connectionState = try await gmailOAuthManager.connect(configuration: BudgetPalConfiguration.gmailOAuthConfiguration)
            state.gmailConnectionState = connectionState
            save()
        } catch {
            state.gmailConnectionState = .failed(.unknown)
            lastError = "Could not connect Gmail."
            save()
        }
    }

    func disconnectGmail() async {
        do {
            state.gmailConnectionState = try await gmailOAuthManager.disconnect()
        } catch {
            state.gmailConnectionState = .disconnected
            lastError = "Could not remove Gmail token."
        }
        setGmailSyncEnabled(false)
        save()
    }

    func setCloudSyncEnabled(_ enabled: Bool) {
        state.cloudSyncStatus = CloudSyncStatusSummary(state: enabled ? .idle : .notConfigured)
        do {
            state.preferences = try BudgetPreferences(
                cadence: state.preferences.cadence,
                currencyCode: state.preferences.currencyCode,
                remindersEnabled: state.preferences.remindersEnabled,
                aiParsingEnabled: state.preferences.aiParsingEnabled,
                cloudSyncEnabled: enabled,
                gmailSyncEnabled: state.preferences.gmailSyncEnabled
            )
        } catch {
            lastError = "Could not update cloud sync setting."
        }
        save()
    }

    func setGmailSyncEnabled(_ enabled: Bool) {
        do {
            state.preferences = try BudgetPreferences(
                cadence: state.preferences.cadence,
                currencyCode: state.preferences.currencyCode,
                remindersEnabled: state.preferences.remindersEnabled,
                aiParsingEnabled: state.preferences.aiParsingEnabled,
                cloudSyncEnabled: state.preferences.cloudSyncEnabled,
                gmailSyncEnabled: enabled
            )
        } catch {
            lastError = "Could not update Gmail sync setting."
        }
        save()
    }

    func refreshExchangeRatesIfNeeded() async {
        let home = state.preferences.currencyCode
        let foreignCurrencies = Set(
            (state.income.map(\.amount.currencyCode) +
                state.bills.map(\.amount.currencyCode) +
                state.expenses.map(\.amount.currencyCode))
                .map { $0.uppercased() }
                .filter { $0 != home }
        )
        guard !foreignCurrencies.isEmpty else { return }

        do {
            var rates = state.exchangeRateCache.rates
            for foreign in foreignCurrencies {
                let forwardRate = try await exchangeRateClient.fetchRate(from: foreign, to: home)
                let reverseRate = try await exchangeRateClient.fetchRate(from: home, to: foreign)
                for rate in [forwardRate, reverseRate] {
                    rates.removeAll {
                        $0.baseCurrencyCode == rate.baseCurrencyCode &&
                            $0.quoteCurrencyCode == rate.quoteCurrencyCode
                    }
                    rates.append(rate)
                }
            }
            state.exchangeRateCache = ExchangeRateCache(rates: rates)
            save()
        } catch {
            lastError = "Could not refresh exchange rates."
        }
    }

    func approveReminderSuggestion(_ insight: BudgetInsight) {
        let billID = insight.detail.sourceRecords.first { $0.kind == .bill }?.id
        state.reminderSuggestionDecisions.append(ReminderSuggestionDecision(
            insightID: insight.id,
            billID: billID,
            state: .approved,
            decidedAt: Date()
        ))
        if let billID, !state.reminderPreferences.contains(where: { $0.billID == billID }) {
            do {
                state.reminderPreferences.append(try ReminderPreference(billID: billID))
            } catch {
                lastError = "Could not approve reminder suggestion."
            }
        }
        reconcileReminders()
        save()
    }

    func dismissReminderSuggestion(_ insight: BudgetInsight) {
        state.reminderSuggestionDecisions.append(ReminderSuggestionDecision(
            insightID: insight.id,
            state: .dismissed,
            decidedAt: Date()
        ))
        save()
    }

    func exportManifest() -> UserDataExportManifest? {
        try? UserDataExportManifest(id: UUID().uuidString, requestedAt: Date())
    }

    func deleteLocalData() {
        var credentialDeletionFailed = false
        do {
            try credentialStore.deletePassword()
        } catch {
            credentialDeletionFailed = true
        }
        state = BudgetPalLocalState.empty()
        save()
        if credentialDeletionFailed {
            lastError = "Could not delete local account password."
        }
    }

    func isPaid(_ bill: Bill) -> Bool {
        if case .paid = bill.paymentState { return true }
        return false
    }

    func paymentState(for occurrence: BillOccurrence) -> PaymentState {
        occurrence.paymentState
    }

    func billSubtitle(_ bill: Bill) -> String {
        let stateLabel = isPaid(bill) ? "Paid" : "Unpaid"
        let amountLabel = bill.amountType == .variableEstimate ? "Variable" : "Fixed"
        let treatmentLabel = bill.spendingTreatment == .expensesTrackedSeparately ? "Payment only" : "Counts in budget"
        return "\(stateLabel) · \(shortDate(bill.dueDate)) · \(amountLabel) · \(treatmentLabel)"
    }

    func billAmountLabel(_ bill: Bill) -> String {
        switch bill.amountType {
        case .fixed:
            return money(bill.amount)
        case .variableEstimate:
            return "Est. \(money(bill.amount))"
        }
    }

    func billAmountLabel(_ bill: BillOccurrence) -> String {
        guard let source = state.bills.first(where: { $0.id == bill.billID }) else {
            return money(bill.amount)
        }
        switch source.amountType {
        case .fixed:
            return money(bill.amount)
        case .variableEstimate:
            return "Est. \(money(bill.amount))"
        }
    }

    func reviewTitle(for item: ReviewQueueItem) -> String {
        item.proposal.merchantOrPayee ?? item.proposal.kind.rawValue.capitalized
    }

    func reviewSubtitle(for item: ReviewQueueItem) -> String {
        let proposal = item.proposal
        let date = (proposal.dueDate ?? proposal.occurredAt).map(shortDate) ?? "Missing date"
        let flags = item.attentionFlags.isEmpty ? "Needs review" : item.attentionFlags.map(\.rawValue).joined(separator: ", ")
        return "\(proposal.kind.rawValue.capitalized) · \(date) · \(flags)"
    }

    func reviewAmountLabel(for item: ReviewQueueItem) -> String {
        item.proposal.amount.map(money) ?? "Missing"
    }

    func reminderEnabled(for billID: UUID) -> Bool {
        state.reminderPreferences.contains { $0.billID == billID && $0.isEnabled }
    }

    private func setReminderEnabled(_ enabled: Bool, for billID: UUID) {
        if enabled {
            if !state.reminderPreferences.contains(where: { $0.billID == billID }) {
                if let preference = try? ReminderPreference(billID: billID) {
                    state.reminderPreferences.append(preference)
                }
            }
        } else {
            state.reminderPreferences.removeAll { $0.billID == billID }
        }
    }

    private func reconcileReminders() {
        reminderScheduler.reconcile(
            bills: state.bills,
            preferences: state.reminderPreferences,
            enabled: state.preferences.remindersEnabled
        )
    }

    private func categoryID(for proposal: ProposedFinancialRecord) -> UUID? {
        switch proposal.kind {
        case .income:
            return state.categories.first { $0.kind == .income }?.id
        case .bill:
            return state.categories.first { $0.kind == .bill }?.id
        case .expense:
            return state.categories.first { $0.kind == .expense && $0.name == proposal.categoryHint }?.id
                ?? state.categories.first { $0.kind == .expense }?.id
        case .payment, .refund:
            return nil
        }
    }

    private func save(_ trustedRecord: TrustedFinancialRecord) {
        switch trustedRecord {
        case let .income(income):
            state.income.append(income)
        case let .bill(bill):
            state.bills.append(bill)
        case let .expense(expense):
            if !state.expenses.contains(where: { existing in
                existing.name == expense.name &&
                    existing.amount == expense.amount &&
                    Calendar.current.isDate(existing.spentAt, inSameDayAs: expense.spentAt)
            }) {
                state.expenses.append(expense)
            }
        }
    }

    func money(_ money: Money) -> String {
        let number = NSDecimalNumber(decimal: money.amount)
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = money.currencyCode
        return formatter.string(from: number) ?? "\(money.currencyCode) \(money.amount)"
    }

    func shortDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    private func save() {
        do {
            let url = storageURL()
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try encoder.encode(state)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
            lastError = nil
        } catch {
            lastError = "Could not save local budget data."
        }
    }

    private func storageURL() -> URL {
        if let explicitStorageURL {
            return explicitStorageURL
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base
            .appendingPathComponent("BudgetPal", isDirectory: true)
            .appendingPathComponent("budgetpal-local.json")
    }

    private func money(from text: String, currencyCode: String? = nil) throws -> Money {
        guard let decimal = Decimal(string: text), decimal > 0 else {
            throw BudgetPalValidationError.nonPositiveAmount
        }
        let selectedCurrency = currencyCode ?? state.preferences.currencyCode
        guard SupportedCurrency(rawValue: selectedCurrency.uppercased()) != nil else {
            throw UserPreferenceValidationError.unsupportedCurrencyCode
        }
        return Money(amount: decimal, currencyCode: selectedCurrency)
    }
}

private extension Array {
    mutating func removeOffsets(_ offsets: IndexSet) {
        for index in offsets.sorted(by: >) {
            remove(at: index)
        }
    }
}
