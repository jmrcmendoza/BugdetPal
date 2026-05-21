import BudgetPalCore
import AuthenticationServices
import SwiftUI

@main
struct BudgetPalApp: App {
    @StateObject private var store = BudgetPalStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

private enum RecordSheet: Identifiable {
    case income(Income?)
    case bill(Bill?)
    case expense(Expense?)
    case category

    var id: String {
        switch self {
        case let .income(record): return "income-\(record?.id.uuidString ?? "new")"
        case let .bill(record): return "bill-\(record?.id.uuidString ?? "new")"
        case let .expense(record): return "expense-\(record?.id.uuidString ?? "new")"
        case .category: return "category"
        }
    }
}

private struct IncomeActualDraft: Identifiable {
    var occurrence: IncomeOccurrence

    var id: String { occurrence.id }
}

private enum RootTab: CaseIterable {
    case dashboard
    case records
    case inbox
    case settings

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .records: return "Records"
        case .inbox: return "Inbox"
        case .settings: return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .records: return "list.bullet.rectangle"
        case .inbox: return "tray.full"
        case .settings: return "gearshape"
        }
    }
}

private struct RootView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var showingOnboarding = false
    @State private var selectedTab: RootTab = .dashboard
    @State private var quickActionSheet: RecordSheet?
    @State private var showingQuickActions = false

    var body: some View {
        Group {
            if !store.hasLocalAccount {
                AccountSetupView()
            } else if !store.isUnlocked {
                LockView()
            } else {
                selectedContent
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    FloatingFooter(
                        selectedTab: $selectedTab,
                        pendingReviewCount: store.pendingReviewCount,
                        addAction: { showingQuickActions = true }
                    )
                }
                .confirmationDialog("Add Record", isPresented: $showingQuickActions, titleVisibility: .hidden) {
                    Button("Income") { quickActionSheet = .income(nil) }
                    Button("Bill") { quickActionSheet = .bill(nil) }
                    Button("Expense") { quickActionSheet = .expense(nil) }
                    Button("Category") { quickActionSheet = .category }
                }
                .sheet(item: $quickActionSheet) { sheet in
                    quickActionView(sheet)
                }
                .task {
                    await store.refreshExchangeRatesIfNeeded()
                }
            }
        }
        .onAppear {
            store.load()
            showingOnboarding = store.hasLocalAccount && store.isUnlocked && !store.state.onboarding.isComplete
        }
        .onChange(of: store.isUnlocked) { _, unlocked in
            showingOnboarding = unlocked && !store.state.onboarding.isComplete
        }
        .sheet(isPresented: $showingOnboarding) {
            OnboardingView()
                .interactiveDismissDisabled()
        }
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .dashboard:
            DashboardView()
        case .records:
            RecordsView()
        case .inbox:
            ReviewInboxView()
        case .settings:
            SettingsView()
        }
    }

    @ViewBuilder
    private func quickActionView(_ sheet: RecordSheet) -> some View {
        switch sheet {
        case let .income(record):
            IncomeFormView(income: record)
        case let .bill(record):
            BillFormView(bill: record)
        case let .expense(record):
            ExpenseFormView(expense: record, categories: store.expenseCategories)
        case .category:
            CategoryFormView()
        }
    }
}

private struct FloatingFooter: View {
    @Binding var selectedTab: RootTab
    var pendingReviewCount: Int
    var addAction: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            HStack(spacing: 0) {
                footerButton(.dashboard)
                footerButton(.records)

                Color.clear
                    .frame(maxWidth: .infinity)

                footerButton(.inbox)
                footerButton(.settings)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(height: 64)
            .background(.regularMaterial, in: Capsule())

            Button(action: addAction) {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(.primary, in: Circle())
                    .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
            }
            .accessibilityLabel("Add record")
            .offset(y: -26)
        }
        .frame(height: FloatingFooterMetrics.reservedHeight, alignment: .bottom)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func footerButton(_ tab: RootTab) -> some View {
        let isSelected = selectedTab == tab

        return Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 19, weight: isSelected ? .semibold : .regular))
                    if tab == .inbox && pendingReviewCount > 0 {
                        Text("\(min(pendingReviewCount, 99))")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .frame(minWidth: 16, minHeight: 16)
                            .padding(.horizontal, pendingReviewCount > 9 ? 3 : 0)
                            .background(.red, in: Capsule())
                            .offset(x: 11, y: -8)
                    }
                }
                Text(tab.title)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background {
                if isSelected {
                    Capsule()
                        .fill(.primary.opacity(0.1))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
    }
}

private enum FloatingFooterMetrics {
    static let reservedHeight: CGFloat = 128
}

private struct FooterListSpacer: View {
    var body: some View {
        Color.clear
            .frame(height: FloatingFooterMetrics.reservedHeight)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

private struct AccountSetupView: View {
    @EnvironmentObject private var store: BudgetPalStore
    private enum Mode: String, CaseIterable, Identifiable {
        case createProfile = "Create Profile"
        case signIn = "Sign In"
        case localOnly = "Local Only"

        var id: String { rawValue }
    }

    @State private var mode: Mode = .createProfile
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var homeCurrency: SupportedCurrency = .defaultHomeCurrency

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    if mode != .localOnly {
                        TextField("Email", text: $email)
                            .autocorrectionDisabled()
                    }
                    SecureField(mode == .signIn ? "Password" : "Password", text: $password)
                    if mode != .signIn {
                        SecureField("Confirm Password", text: $confirmPassword)
                    }
                }
                Section("Home Currency") {
                    Picker("Currency", selection: $homeCurrency) {
                        ForEach(SupportedCurrency.allCases) { currency in
                            Text("\(currency.rawValue) - \(currency.displayName)").tag(currency)
                        }
                    }
                }
                if let lastError = store.lastError {
                    Text(lastError)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle("Create Account")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(actionTitle) {
                        submit()
                    }
                    .disabled(!canCreate)
                }
            }
        }
    }

    private var canCreate: Bool {
        switch mode {
        case .createProfile:
            return !email.isEmpty && !password.isEmpty && password == confirmPassword
        case .signIn:
            return !email.isEmpty && !password.isEmpty
        case .localOnly:
            return !password.isEmpty && password == confirmPassword
        }
    }

    private var actionTitle: String {
        switch mode {
        case .createProfile: return "Create"
        case .signIn: return "Sign In"
        case .localOnly: return "Create"
        }
    }

    private func submit() {
        switch mode {
        case .createProfile:
            Task { await store.createAccountProfile(email: email, password: password, homeCurrency: homeCurrency) }
        case .signIn:
            Task { await store.signInAccountProfile(email: email, password: password, homeCurrency: homeCurrency) }
        case .localOnly:
            store.createLocalAccount(password: password, homeCurrency: homeCurrency)
        }
    }
}

private struct LockView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Unlock BudgetPal") {
                    SecureField("Password", text: $password)
                    Button("Unlock") {
                        store.unlock(password: password)
                    }
                    .disabled(password.isEmpty)
                }
                if let lastError = store.lastError {
                    Text(lastError)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle("BudgetPal Locked")
        }
    }
}

private struct DashboardView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var incomeActualDraft: IncomeActualDraft?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Safe to Spend")
                            .font(.headline)
                        Text(store.money(store.safeToSpend.safeToSpend))
                            .font(.largeTitle.weight(.semibold))
                            .foregroundStyle(store.safeToSpend.safeToSpend.amount < 0 ? .red : .primary)
                        Text("\(store.state.budgetPeriod.name) · \(store.state.preferences.cadence.label)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("This Period") {
                    StatRow(title: "Income", value: store.money(store.safeToSpend.periodIncome))
                    StatRow(title: "Expenses", value: store.money(store.safeToSpend.periodExpenses))
                    StatRow(title: "Unpaid Bills", value: store.money(store.safeToSpend.unpaidBills))
                    StatRow(title: "Paid Bills", value: store.money(store.safeToSpend.paidBills))
                }

                Section("Income This Period") {
                    if store.incomeOccurrences.isEmpty {
                        Text("No income recorded for this period.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.incomeOccurrences) { income in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(income.name)
                                    Text(store.shortDate(income.receivedDate))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(store.incomeAmountLabel(income))
                                if income.amountType == .variableEstimate {
                                    Button {
                                        incomeActualDraft = IncomeActualDraft(occurrence: income)
                                    } label: {
                                        Image(systemName: "pencil.circle")
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Set actual income")
                                }
                            }
                        }
                    }
                }

                Section("Upcoming Unpaid Bills") {
                    if store.safeToSpend.upcomingUnpaidBills.isEmpty {
                        Text("No unpaid bills remaining.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.safeToSpend.upcomingUnpaidBills) { bill in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(bill.name)
                                    Text(store.shortDate(bill.dueDate))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(store.billAmountLabel(bill))
                                Button {
                                    store.togglePaidState(for: bill.billID, occurrenceDate: bill.dueDate)
                                } label: {
                                    Image(systemName: "checkmark.circle")
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Mark paid")
                            }
                        }
                    }
                }

                Section("Insights") {
                    let insights = store.insights
                    if insights.isEmpty {
                        Text("Insights will appear after BudgetPal has enough trusted records.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(insights) { insight in
                            NavigationLink {
                                InsightDetailView(insight: insight)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(insight.title)
                                    Text(insight.summary)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                FooterListSpacer()
            }
            .navigationTitle("BudgetPal")
            .sheet(item: $incomeActualDraft) { draft in
                IncomeActualAmountView(occurrence: draft.occurrence)
            }
        }
    }
}

private struct RecordsView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var sheet: RecordSheet?

    var body: some View {
        NavigationStack {
            List {
                Section("Income") {
                    ForEach(store.state.income) { income in
                        Button {
                            sheet = .income(income)
                        } label: {
                            RecordRow(title: income.name, subtitle: store.shortDate(income.receivedDate), amount: store.incomeAmountLabel(income))
                        }
                    }
                    .onDelete { store.deleteIncome(at: $0) }
                }

                Section("Bills") {
                    ForEach(store.state.bills) { bill in
                        Button {
                            sheet = .bill(bill)
                        } label: {
                            HStack {
                                RecordRow(title: bill.name, subtitle: store.billSubtitle(bill), amount: store.billAmountLabel(bill))
                                Spacer()
                                Image(systemName: store.isPaid(bill) ? "checkmark.circle.fill" : "circle")
                            }
                        }
                    }
                    .onDelete { store.deleteBills(at: $0) }
                }

                Section("Expenses") {
                    ForEach(store.state.expenses) { expense in
                        Button {
                            sheet = .expense(expense)
                        } label: {
                            RecordRow(title: expense.name, subtitle: store.shortDate(expense.spentAt), amount: store.money(expense.amount))
                        }
                    }
                    .onDelete { store.deleteExpenses(at: $0) }
                }

                Section("Categories") {
                    ForEach(store.state.categories) { category in
                        HStack {
                            Text(category.name)
                            Spacer()
                            Text(category.kind.rawValue.capitalized)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                FooterListSpacer()
            }
            .navigationTitle("Records")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Menu {
                        Button("Income") { sheet = .income(nil) }
                        Button("Bill") { sheet = .bill(nil) }
                        Button("Expense") { sheet = .expense(nil) }
                        Button("Category") { sheet = .category }
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                    .accessibilityLabel("Add record")
                }
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case let .income(record):
                    IncomeFormView(income: record)
                case let .bill(record):
                    BillFormView(bill: record)
                case let .expense(record):
                    ExpenseFormView(expense: record, categories: store.expenseCategories)
                case .category:
                    CategoryFormView()
                }
            }
        }
    }
}

private struct ReviewInboxView: View {
    @EnvironmentObject private var store: BudgetPalStore

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task {
                            await store.syncGmailNow()
                        }
                    } label: {
                        if store.isGmailSyncing {
                            Label("Syncing Gmail...", systemImage: "arrow.triangle.2.circlepath")
                        } else {
                            Label("Sync Gmail now", systemImage: "envelope.badge")
                        }
                    }
                    .disabled(!store.state.preferences.gmailSyncEnabled || store.isGmailSyncing)
                    Button("Run sample local scan") {
                        store.enqueueSampleScan()
                    }
                }

                if store.isGmailSyncing || store.lastGmailSyncStatus != nil || store.lastError != nil {
                    Section("Sync Status") {
                        if store.isGmailSyncing {
                            HStack {
                                ProgressView()
                                Text(store.lastGmailSyncStatus ?? "Checking Gmail...")
                            }
                        } else if let status = store.lastGmailSyncStatus {
                            Text(status)
                                .foregroundStyle(.secondary)
                        }
                        if let lastError = store.lastError {
                            Text(lastError)
                                .foregroundStyle(.red)
                        }
                    }
                }

                if !store.state.pendingPatternContributionPrompts.isEmpty {
                    Section("Improve Parsing") {
                        ForEach(store.state.pendingPatternContributionPrompts) { submission in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Share anonymous rule for \(submission.pattern.match.senderDomain)?")
                                Text("BudgetPal will send only sanitized labels and sender domain, not email text or amounts.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack {
                                    Button("Share") {
                                        Task {
                                            await store.submitPatternContribution(submission.id)
                                        }
                                    }
                                    .buttonStyle(.borderless)
                                    Button("Dismiss") {
                                        store.dismissPatternContribution(submission.id)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }

                if store.pendingReviewItems.isEmpty {
                    Text("No proposed records to review.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.pendingReviewItems) { item in
                        NavigationLink {
                            ReviewProposalView(item: item)
                        } label: {
                            RecordRow(
                                title: store.reviewTitle(for: item),
                                subtitle: store.reviewSubtitle(for: item),
                                amount: store.reviewAmountLabel(for: item)
                            )
                        }
                    }
                }

                FooterListSpacer()
            }
            .navigationTitle("Review Inbox")
        }
    }
}

private struct ReviewProposalView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var item: ReviewQueueItem
    @State private var name: String
    @State private var amount: String
    @State private var currencyCode: String
    @State private var date: Date
    @State private var spendingTreatment: BillSpendingTreatment

    init(item: ReviewQueueItem) {
        self.item = item
        _name = State(initialValue: item.proposal.merchantOrPayee ?? "")
        _amount = State(initialValue: item.proposal.amount.map { "\($0.amount)" } ?? "")
        _currencyCode = State(initialValue: item.proposal.amount?.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _date = State(initialValue: item.proposal.dueDate ?? item.proposal.occurredAt ?? Date())
        _spendingTreatment = State(initialValue: item.proposal.billSpendingTreatment ?? .countsAsBill)
    }

    var body: some View {
        Form {
            Section("Detected Record") {
                StatRow(title: "Type", value: item.proposal.kind.rawValue.capitalized)
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
                CurrencyPicker(selection: $currencyCode)
                DatePicker(item.proposal.kind == .bill ? "Due" : "Date", selection: $date, displayedComponents: .date)
            }

            if item.proposal.kind == .bill && item.proposal.billAmountType == .variableEstimate {
                Section("Spending") {
                    Picker("Count this as", selection: $spendingTreatment) {
                        Text("Use statement as bill").tag(BillSpendingTreatment.countsAsBill)
                        Text("Purchases tracked separately").tag(BillSpendingTreatment.expensesTrackedSeparately)
                    }
                }
            }

            if !item.attentionFlags.isEmpty {
                Section("Flags") {
                    ForEach(item.attentionFlags, id: \.self) { flag in
                        Text(flag.rawValue.capitalized)
                    }
                }
            }

            Section {
                Button("Confirm") {
                    store.confirmProposal(
                        item.id,
                        name: name,
                        amountText: amount,
                        date: date,
                        categoryID: nil,
                        currencyCode: currencyCode,
                        spendingTreatment: spendingTreatment
                    )
                    dismiss()
                }
                .disabled(!canConfirm)

                Button("Defer") {
                    store.deferProposal(item.id)
                    dismiss()
                }

                if let target = store.pendingReviewItems.first(where: { $0.id != item.id }) {
                    Button("Merge with first pending duplicate") {
                        store.mergeProposal(item.id, into: target.id)
                        dismiss()
                    }
                }

                Button("Reject", role: .destructive) {
                    store.rejectProposal(item.id)
                    dismiss()
                }
            }
        }
        .navigationTitle("Review")
    }

    private var canConfirm: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            Decimal(string: amount) != nil &&
            item.proposal.kind != .payment &&
            item.proposal.kind != .refund
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var cloudEnabled = false
    @State private var aiEnabled = false

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    StatRow(title: "Home Currency", value: store.homeCurrencyCode)
                    StatRow(title: "Unlocked Until", value: sessionExpiryLabel)
                    Button("Lock BudgetPal") {
                        store.lock()
                    }
                }

                Section("Profile Sync") {
                    if store.hasAccountProfile {
                        StatRow(title: "Email", value: store.state.accountProfile.email ?? "Signed in")
                        StatRow(title: "Status", value: store.state.accountProfile.syncStatus.rawValue)
                        StatRow(title: "Last Sync", value: profileSyncLabel)
                        Button("Sync Now") {
                            Task { await store.syncProfileNow() }
                        }
                        Button("Sign Out") {
                            Task { await store.signOutAccountProfile() }
                        }
                        Button("Delete Profile and Local Data", role: .destructive) {
                            Task { await store.deleteAccountProfileAndLocalData() }
                        }
                    } else {
                        Text("Use a BudgetPal profile to sync trusted records and watched merchants across devices.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Privacy") {
                    Text("Budget records are local-first. Email and AI proposals require review before they affect Safe to Spend.")
                    if !store.safeToSpend.conversionWarnings.isEmpty {
                        Text("Some foreign-currency records are not included until exchange rates refresh.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Section("Integrations") {
                    Toggle("Gmail sync", isOn: Binding(
                        get: { store.state.preferences.gmailSyncEnabled },
                        set: { store.setGmailSyncEnabled($0) }
                    ))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("AI Beta Access")
                            .font(.headline)
                        if store.hasAIBetaAccess {
                            Text("Enabled for this Apple ID.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            aiBetaStatusRows
                            Toggle("OpenAI automations", isOn: Binding(
                                get: { store.state.aiParsingSettings.isEnabled },
                                set: { store.setOpenAIAutomationsEnabled($0) }
                            ))
                            Button("Refresh AI access") {
                                Task { await store.refreshAIBetaFeatureFlags() }
                            }
                            Button("Sign out of AI beta", role: .destructive) {
                                store.signOutAIBeta()
                            }
                        } else {
                            Text("Invite-only beta. Gmail shared-pattern parsing remains available without AI access.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            aiBetaStatusRows
                            SignInWithAppleButton(.signIn) { request in
                                store.beginAIBetaSignInRequest()
                                request.requestedScopes = [.email]
                            } onCompletion: { result in
                                switch result {
                                case let .success(authorization):
                                    guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                                        store.completeAIBetaSignInMissingToken(appleUserID: nil, emailWasReturned: false)
                                        return
                                    }
                                    guard let tokenData = credential.identityToken,
                                          let token = String(data: tokenData, encoding: .utf8) else {
                                        store.completeAIBetaSignInMissingToken(
                                            appleUserID: credential.user,
                                            emailWasReturned: credential.email != nil
                                        )
                                        return
                                    }
                                    Task {
                                        await store.completeAIBetaSignIn(
                                            appleUserID: credential.user,
                                            identityToken: token,
                                            email: credential.email
                                        )
                                    }
                                case let .failure(error):
                                    store.recordAIBetaSignInFailure(error)
                                }
                            }
                            .frame(height: 44)
                            #if DEBUG
                            Button("Use local AI beta") {
                                Task { await store.completeLocalAIBetaSignInForDebug() }
                            }
                            .font(.caption)
                            #endif
                        }
                    }
                }

                Section("Gmail") {
                    StatRow(title: "Status", value: gmailStatus)
                    StatRow(title: "Client", value: "Configured")
                    StatRow(title: "Bundle", value: BudgetPalConfiguration.bundleIdentifier)
                    Text("Gmail must be connected on each device. Your watched merchants can sync with your BudgetPal profile.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    NavigationLink("Watched Merchants") {
                        WatchedMerchantsView()
                    }
                    Button("Connect Gmail") {
                        Task {
                            await store.connectGmail()
                        }
                    }
                    Button("Disconnect Gmail", role: .destructive) {
                        store.disconnectGmail()
                    }
                }

                Section("iCloud Backup") {
                    StatRow(title: "Status", value: store.state.cloudSyncStatus.state.rawValue)
                    Toggle("Trusted-record sync", isOn: Binding(
                        get: { store.state.preferences.cloudSyncEnabled },
                        set: { store.setCloudSyncEnabled($0) }
                    ))
                }

                Section("Support") {
                    NavigationLink("Support and privacy guidance") {
                        SupportView()
                    }
                    if let manifest = store.exportManifest() {
                        Text("Export includes: \(manifest.includedRecordKinds.map(\.rawValue).joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("Delete local data", role: .destructive) {
                        store.deleteLocalData()
                    }
                }

                FooterListSpacer()
            }
            .navigationTitle("Settings")
        }
    }

    @ViewBuilder
    private var aiBetaStatusRows: some View {
        StatRow(title: "AI beta", value: store.aiBetaSignInStatusText)
            .font(.caption)
        ForEach(Array(store.aiBetaSignInDebugDetails.enumerated()), id: \.offset) { _, detail in
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var gmailStatus: String {
        switch store.state.gmailConnectionState {
        case .disconnected:
            return "Disconnected"
        case .connecting:
            return "Connecting"
        case .connected:
            return "Connected"
        case let .failed(error):
            switch error {
            case .missingRequiredScope:
                return "OAuth setup pending"
            case .userDeniedPermission:
                return "Permission denied"
            case .expiredToken:
                return "Token expired"
            case .revokedAccess:
                return "Access revoked"
            case .providerUnavailable:
                return "Provider unavailable"
            case .unknown:
                return "Needs setup"
            }
        }
    }

    private var sessionExpiryLabel: String {
        if store.state.accountProfile.canUseCachedSession {
            return "Profile session"
        }
        guard let date = store.state.localAccount.sessionExpiresAt else {
            return "Locked"
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private var profileSyncLabel: String {
        guard let date = store.state.accountProfile.lastSyncAt else {
            return "Never"
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

private struct WatchedMerchantsView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var showingAdd = false

    var body: some View {
        List {
            if store.state.merchantWatchlist.isEmpty {
                Text("No watched merchants.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.state.merchantWatchlist) { entry in
                    NavigationLink {
                        MerchantWatchlistFormView(entry: entry)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.displayName)
                            Text(entry.senderDomain)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete(perform: store.deleteMerchantWatchlistEntries)
            }
        }
        .navigationTitle("Watched Merchants")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add") {
                    showingAdd = true
                }
            }
        }
        .sheet(isPresented: $showingAdd) {
            MerchantWatchlistFormView(entry: nil)
                .environmentObject(store)
        }
    }
}

private struct MerchantWatchlistFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var entry: MerchantWatchlistEntry?

    @State private var senderDomain: String
    @State private var displayName: String
    @State private var defaultCategoryID: UUID
    @State private var allowExpenses: Bool
    @State private var allowBills: Bool
    @State private var isEnabled: Bool

    init(entry: MerchantWatchlistEntry?) {
        self.entry = entry
        _senderDomain = State(initialValue: entry?.senderDomain ?? "")
        _displayName = State(initialValue: entry?.displayName ?? "")
        _defaultCategoryID = State(initialValue: entry?.defaultCategoryID ?? UUID())
        _allowExpenses = State(initialValue: entry?.allowedRecordKinds.contains(.expense) ?? true)
        _allowBills = State(initialValue: entry?.allowedRecordKinds.contains(.bill) ?? true)
        _isEnabled = State(initialValue: entry?.isEnabled ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Merchant") {
                    TextField("steampowered.com", text: $senderDomain)
                        .autocorrectionDisabled()
                    TextField("Display name", text: $displayName)
                    Toggle("Enabled", isOn: $isEnabled)
                }

                Section("Defaults") {
                    Picker("Category", selection: $defaultCategoryID) {
                        ForEach(store.expenseCategories) { category in
                            Text(category.name).tag(category.id)
                        }
                    }
                    Toggle("Create expenses", isOn: $allowExpenses)
                    Toggle("Create bills", isOn: $allowBills)
                }
            }
            .navigationTitle(entry == nil ? "Add Merchant" : "Edit Merchant")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
            .onAppear {
                if entry == nil || !store.expenseCategories.contains(where: { $0.id == defaultCategoryID }) {
                    defaultCategoryID = store.expenseCategories.first?.id ?? defaultCategoryID
                }
            }
        }
    }

    private var allowedKinds: [ProposedRecordKind] {
        var kinds: [ProposedRecordKind] = []
        if allowExpenses { kinds.append(.expense) }
        if allowBills { kinds.append(.bill) }
        return kinds
    }

    private func save() {
        if let entry {
            store.updateMerchantWatchlistEntry(
                id: entry.id,
                senderDomain: senderDomain,
                displayName: displayName,
                defaultCategoryID: defaultCategoryID,
                allowedRecordKinds: allowedKinds,
                isEnabled: isEnabled
            )
        } else {
            store.addMerchantWatchlistEntry(
                senderDomain: senderDomain,
                displayName: displayName,
                defaultCategoryID: defaultCategoryID,
                allowedRecordKinds: allowedKinds,
                isEnabled: isEnabled
            )
        }
        if store.lastError == nil {
            dismiss()
        }
    }
}

private struct SupportView: View {
    var body: some View {
        List {
            Section("Help") {
                Text("Contact support from your App Store support URL or TestFlight feedback channel.")
                Text("Do not include balances, bill names, merchant names, raw email text, screenshots with account numbers, or OAuth tokens.")
            }
            Section("Data") {
                Text("Deleting your BudgetPal profile removes synced profile records and the account identity. Local deletion removes data only on this device.")
                Text("Disconnecting Gmail stops future scans and removes token state. Confirmed budget records stay until you delete them.")
                Text("Deleting local data removes trusted records, proposals, reminder preferences, and local settings on this device.")
            }
        }
        .navigationTitle("Support")
    }
}

private struct InsightDetailView: View {
    @EnvironmentObject private var store: BudgetPalStore
    var insight: BudgetInsight
    @State private var aiSummary: AIInsightSummary?
    @State private var isSummarizing = false

    var body: some View {
        List {
            Section("Summary") {
                Text(insight.summary)
                Text(insight.detail.explanation)
                    .foregroundStyle(.secondary)
            }
            if store.canUseAIAssist {
                Section("AI Explanation") {
                    if let aiSummary {
                        Text(aiSummary.text)
                        ForEach(aiSummary.caveats, id: \.self) { caveat in
                            Text(caveat)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button(isSummarizing ? "Explaining..." : "Explain") {
                        Task { await summarize() }
                    }
                    .disabled(isSummarizing)
                }
            }
            Section("Inputs") {
                ForEach(insight.detail.calculationInputs, id: \.self) { input in
                    Text(input)
                }
            }
            Section("Sources") {
                ForEach(insight.detail.sourceRecords) { source in
                    StatRow(title: source.kind.rawValue.capitalized, value: source.displayName)
                }
            }
            if insight.type == .notificationSuggestion {
                Section {
                    Button("Approve reminder suggestion") {
                        store.approveReminderSuggestion(insight)
                    }
                    Button("Dismiss suggestion") {
                        store.dismissReminderSuggestion(insight)
                    }
                }
            }
        }
        .navigationTitle(insight.title)
    }

    private func summarize() async {
        isSummarizing = true
        defer { isSummarizing = false }
        aiSummary = await store.summarizeInsightWithAI(insight)
    }
}

private struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    @State private var cadence = "Monthly"
    @State private var remindersEnabled = false
    @State private var acceptedPrivacy = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Welcome") {
                    Text("BudgetPal helps you see what is safe to spend after income, bills, and expenses.")
                }
                Section("Budget") {
                    Picker("Cadence", selection: $cadence) {
                        Text("Monthly").tag("Monthly")
                        Text("Every 14 days").tag("Every 14 days")
                    }
                    StatRow(title: "Home Currency", value: store.homeCurrencyCode)
                }
                Section("Privacy") {
                    Toggle("I understand BudgetPal is local-first and proposals need review", isOn: $acceptedPrivacy)
                    Toggle("Ask for bill reminders", isOn: $remindersEnabled)
                }
            }
            .navigationTitle("Set Up BudgetPal")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        store.completeOnboarding(
                            cadence: cadence == "Monthly" ? .monthly : .payCycle(days: 14),
                            currencyCode: store.homeCurrencyCode,
                            remindersEnabled: remindersEnabled,
                            acceptedPrivacy: acceptedPrivacy
                        )
                        dismiss()
                    }
                    .disabled(!acceptedPrivacy)
                }
            }
        }
    }
}

private struct StatRow: View {
    var title: String
    var value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct RecordRow: View {
    var title: String
    var subtitle: String
    var amount: String

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(amount)
                .fontWeight(.medium)
        }
    }
}

private struct CurrencyPicker: View {
    @Binding var selection: String

    var body: some View {
        Picker("Currency", selection: $selection) {
            ForEach(SupportedCurrency.allCases) { currency in
                Text(currency.rawValue).tag(currency.rawValue)
            }
        }
    }
}

private struct IncomeFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var income: Income?
    @State private var name: String
    @State private var amount: String
    @State private var amountType: IncomeAmountType
    @State private var currencyCode: String
    @State private var date: Date
    @State private var repeatsMonthly: Bool
    @State private var draftText = ""
    @State private var isDrafting = false

    init(income: Income? = nil) {
        self.income = income
        _name = State(initialValue: income?.name ?? "")
        _amount = State(initialValue: income.map { "\($0.amount.amount)" } ?? "")
        _amountType = State(initialValue: income?.amountType ?? .fixed)
        _currencyCode = State(initialValue: income?.amount.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _date = State(initialValue: income?.receivedDate ?? Date())
        _repeatsMonthly = State(initialValue: income?.recurrence != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                if store.canUseAIAssist && income == nil {
                    Section("AI Assistance") {
                        TextField("e.g. salary 50000 every month", text: $draftText)
                        Button(isDrafting ? "Drafting..." : "Draft from text") {
                            Task { await applyDraft() }
                        }
                        .disabled(isDrafting || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                TextField("Name", text: $name)
                Picker("Amount Type", selection: $amountType) {
                    Text("Fixed").tag(IncomeAmountType.fixed)
                    Text("Monthly Variable").tag(IncomeAmountType.variableEstimate)
                }
                TextField(amountType == .fixed ? "Amount" : "Estimated Amount", text: $amount)
                CurrencyPicker(selection: $currencyCode)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Toggle("Repeats monthly", isOn: $repeatsMonthly)
            }
            .navigationTitle(income == nil ? "Add Income" : "Edit Income")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
            .onAppear {
                if income == nil {
                    currencyCode = store.homeCurrencyCode
                }
            }
        }
    }

    private func save() {
        if let income {
            store.updateIncome(
                id: income.id,
                name: name,
                amountText: amount,
                amountType: amountType,
                date: date,
                repeatsMonthly: repeatsMonthly,
                currencyCode: currencyCode
            )
        } else {
            store.addIncome(
                name: name,
                amountText: amount,
                amountType: amountType,
                date: date,
                repeatsMonthly: repeatsMonthly,
                currencyCode: currencyCode
            )
        }
        dismiss()
    }

    private func applyDraft() async {
        isDrafting = true
        defer { isDrafting = false }
        guard let draft = await store.draftRecordFromText(draftText, preferredKind: .income) else { return }
        if draft.kind == .income {
            name = draft.name ?? name
            amount = draft.amount.map { "\($0.amount)" } ?? amount
            currencyCode = draft.amount?.currencyCode ?? currencyCode
            date = draft.date ?? date
            repeatsMonthly = draft.repeatsMonthly
        }
    }
}

private struct IncomeActualAmountView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var occurrence: IncomeOccurrence
    @State private var amount: String
    @State private var currencyCode: String

    init(occurrence: IncomeOccurrence) {
        self.occurrence = occurrence
        _amount = State(initialValue: occurrence.isActualAmount ? "\(occurrence.amount.amount)" : "")
        _currencyCode = State(initialValue: occurrence.amount.currencyCode)
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(occurrence.name)
                Text(store.shortDate(occurrence.receivedDate))
                    .foregroundStyle(.secondary)
                TextField("Actual Amount", text: $amount)
                CurrencyPicker(selection: $currencyCode)
            }
            .navigationTitle("Actual Income")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
        }
    }

    private func save() {
        store.setIncomeActualAmount(
            incomeID: occurrence.incomeID,
            occurrenceDate: occurrence.receivedDate,
            amountText: amount,
            currencyCode: currencyCode
        )
        dismiss()
    }
}

private struct BillFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var bill: Bill?
    @State private var name: String
    @State private var amount: String
    @State private var currencyCode: String
    @State private var amountType: BillAmountType
    @State private var spendingTreatment: BillSpendingTreatment
    @State private var dueDate: Date
    @State private var isPaid: Bool
    @State private var repeatsMonthly: Bool
    @State private var categoryID: UUID
    @State private var reminderEnabled: Bool
    @State private var draftText = ""
    @State private var isDrafting = false

    init(bill: Bill? = nil) {
        self.bill = bill
        _name = State(initialValue: bill?.name ?? "")
        _amount = State(initialValue: bill.map { "\($0.amount.amount)" } ?? "")
        _currencyCode = State(initialValue: bill?.amount.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _amountType = State(initialValue: bill?.amountType ?? .fixed)
        _spendingTreatment = State(initialValue: bill?.spendingTreatment ?? .countsAsBill)
        _dueDate = State(initialValue: bill?.dueDate ?? Date())
        _isPaid = State(initialValue: {
            if case .paid = bill?.paymentState { return true }
            return false
        }())
        _repeatsMonthly = State(initialValue: bill?.recurrence != nil)
        _categoryID = State(initialValue: bill?.categoryID ?? UUID())
        _reminderEnabled = State(initialValue: false)
    }

    var body: some View {
        NavigationStack {
            Form {
                if store.canUseAIAssist && bill == nil {
                    Section("AI Assistance") {
                        TextField("e.g. BPI card varies due every 20th", text: $draftText)
                        Button(isDrafting ? "Drafting..." : "Draft from text") {
                            Task { await applyDraft() }
                        }
                        .disabled(isDrafting || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                TextField("Name", text: $name)
                Picker("Category", selection: $categoryID) {
                    ForEach(store.billCategories) { category in
                        Text(category.name).tag(category.id)
                    }
                }
                Picker("Amount Type", selection: $amountType) {
                    Text("Fixed").tag(BillAmountType.fixed)
                    Text("Monthly Variable").tag(BillAmountType.variableEstimate)
                }
                if amountType == .variableEstimate {
                    Picker("Spending", selection: $spendingTreatment) {
                        Text("Use statement as bill").tag(BillSpendingTreatment.countsAsBill)
                        Text("Purchases tracked separately").tag(BillSpendingTreatment.expensesTrackedSeparately)
                    }
                }
                TextField(amountType == .fixed ? "Amount" : "Estimated Amount", text: $amount)
                CurrencyPicker(selection: $currencyCode)
                DatePicker("Due Date", selection: $dueDate, displayedComponents: .date)
                Toggle("Paid", isOn: $isPaid)
                Toggle("Repeats monthly", isOn: $repeatsMonthly)
                Toggle("Reminder", isOn: $reminderEnabled)
            }
            .onAppear {
                if let bill {
                    categoryID = bill.categoryID ?? store.billCategories.first?.id ?? UUID()
                    reminderEnabled = store.reminderEnabled(for: bill.id)
                } else {
                    categoryID = store.billCategories.first?.id ?? UUID()
                    currencyCode = store.homeCurrencyCode
                }
            }
            .navigationTitle(bill == nil ? "Add Bill" : "Edit Bill")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
        }
    }

    private func save() {
        let treatment = amountType == .fixed ? .countsAsBill : spendingTreatment
        if let bill {
            store.updateBill(
                id: bill.id,
                name: name,
                amountText: amount,
                amountType: amountType,
                spendingTreatment: treatment,
                dueDate: dueDate,
                isPaid: isPaid,
                repeatsMonthly: repeatsMonthly,
                categoryID: categoryID,
                reminderEnabled: reminderEnabled,
                currencyCode: currencyCode
            )
        } else {
            store.addBill(
                name: name,
                amountText: amount,
                amountType: amountType,
                spendingTreatment: treatment,
                dueDate: dueDate,
                isPaid: isPaid,
                repeatsMonthly: repeatsMonthly,
                categoryID: categoryID,
                reminderEnabled: reminderEnabled,
                currencyCode: currencyCode
            )
        }
        dismiss()
    }

    private func applyDraft() async {
        isDrafting = true
        defer { isDrafting = false }
        guard let draft = await store.draftRecordFromText(draftText, preferredKind: .bill) else { return }
        if draft.kind == .bill {
            name = draft.name ?? name
            amount = draft.amount.map { "\($0.amount)" } ?? amount
            currencyCode = draft.amount?.currencyCode ?? currencyCode
            dueDate = draft.date ?? dueDate
            repeatsMonthly = draft.repeatsMonthly
            amountType = draft.billAmountType ?? amountType
            spendingTreatment = draft.billSpendingTreatment ?? spendingTreatment
            if let categoryName = draft.categoryName,
               let category = store.billCategories.first(where: { $0.name.caseInsensitiveCompare(categoryName) == .orderedSame }) {
                categoryID = category.id
            }
        }
    }
}

private struct ExpenseFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var expense: Expense?
    @State private var name: String
    @State private var amount: String
    @State private var currencyCode: String
    @State private var date: Date
    @State private var categoryID: UUID
    @State private var draftText = ""
    @State private var isDrafting = false
    @State private var isSuggestingCategory = false
    private var categories: [BudgetCategory]

    init(expense: Expense? = nil, categories: [BudgetCategory]) {
        self.expense = expense
        self.categories = categories
        _name = State(initialValue: expense?.name ?? "")
        _amount = State(initialValue: expense.map { "\($0.amount.amount)" } ?? "")
        _currencyCode = State(initialValue: expense?.amount.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _date = State(initialValue: expense?.spentAt ?? Date())
        _categoryID = State(initialValue: expense?.categoryID ?? categories.first?.id ?? UUID())
    }

    var body: some View {
        NavigationStack {
            Form {
                if store.canUseAIAssist && expense == nil {
                    Section("AI Assistance") {
                        TextField("e.g. groceries 850 today", text: $draftText)
                        Button(isDrafting ? "Drafting..." : "Draft from text") {
                            Task { await applyDraft() }
                        }
                        .disabled(isDrafting || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button(isSuggestingCategory ? "Suggesting..." : "Suggest category") {
                            Task { await suggestCategory() }
                        }
                        .disabled(isSuggestingCategory || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
                CurrencyPicker(selection: $currencyCode)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Picker("Category", selection: $categoryID) {
                    ForEach(categories) { category in
                        Text(category.name).tag(category.id)
                    }
                }
            }
            .navigationTitle(expense == nil ? "Add Expense" : "Edit Expense")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
            .onAppear {
                if expense == nil {
                    currencyCode = store.homeCurrencyCode
                }
            }
        }
    }

    private func save() {
        if let expense {
            store.updateExpense(id: expense.id, name: name, amountText: amount, date: date, categoryID: categoryID, currencyCode: currencyCode)
        } else {
            store.addExpense(name: name, amountText: amount, date: date, categoryID: categoryID, currencyCode: currencyCode)
        }
        dismiss()
    }

    private func applyDraft() async {
        isDrafting = true
        defer { isDrafting = false }
        guard let draft = await store.draftRecordFromText(draftText, preferredKind: .expense) else { return }
        if draft.kind == .expense {
            name = draft.name ?? name
            amount = draft.amount.map { "\($0.amount)" } ?? amount
            currencyCode = draft.amount?.currencyCode ?? currencyCode
            date = draft.date ?? date
            if let categoryName = draft.categoryName,
               let category = categories.first(where: { $0.name.caseInsensitiveCompare(categoryName) == .orderedSame }) {
                categoryID = category.id
            }
        }
    }

    private func suggestCategory() async {
        isSuggestingCategory = true
        defer { isSuggestingCategory = false }
        if let suggestedID = await store.suggestExpenseCategory(name: name, amountText: amount, currencyCode: currencyCode) {
            categoryID = suggestedID
        }
    }
}

private struct CategoryFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    @State private var name = ""
    @State private var kind: CategoryKind = .expense

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Kind", selection: $kind) {
                    Text("Income").tag(CategoryKind.income)
                    Text("Bill").tag(CategoryKind.bill)
                    Text("Expense").tag(CategoryKind.expense)
                }
            }
            .navigationTitle("Add Category")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.addCategory(name: name, kind: kind)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

@ToolbarContentBuilder
private func formToolbar(save: @escaping () -> Void, cancel: @escaping () -> Void) -> some ToolbarContent {
    ToolbarItem(placement: .cancellationAction) {
        Button("Cancel", action: cancel)
    }
    ToolbarItem(placement: .confirmationAction) {
        Button("Save", action: save)
    }
}
