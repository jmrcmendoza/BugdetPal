import BudgetPalCore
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

private struct RootView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var showingOnboarding = false

    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("Dashboard", systemImage: "gauge.with.dots.needle.33percent") }

            RecordsView()
                .tabItem { Label("Records", systemImage: "list.bullet.rectangle") }

            ReviewInboxView()
                .tabItem { Label("Inbox", systemImage: "tray.full") }
                .badge(store.pendingReviewCount)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .onAppear {
            store.load()
            showingOnboarding = !store.state.onboarding.isComplete
        }
        .sheet(isPresented: $showingOnboarding) {
            OnboardingView()
                .interactiveDismissDisabled()
        }
    }
}

private struct DashboardView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var sheet: RecordSheet?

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

                Section("Quick Actions") {
                    HStack {
                        Button("Income") { sheet = .income(nil) }
                        Spacer()
                        Button("Bill") { sheet = .bill(nil) }
                        Spacer()
                        Button("Expense") { sheet = .expense(nil) }
                    }
                }

                Section("This Period") {
                    StatRow(title: "Income", value: store.money(store.safeToSpend.periodIncome))
                    StatRow(title: "Expenses", value: store.money(store.safeToSpend.periodExpenses))
                    StatRow(title: "Unpaid Bills", value: store.money(store.safeToSpend.unpaidBills))
                    StatRow(title: "Paid Bills", value: store.money(store.safeToSpend.paidBills))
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
            }
            .navigationTitle("BudgetPal")
            .sheet(item: $sheet) { sheet in
                sheetView(sheet)
            }
        }
    }

    @ViewBuilder
    private func sheetView(_ sheet: RecordSheet) -> some View {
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
                            RecordRow(title: income.name, subtitle: store.shortDate(income.receivedDate), amount: store.money(income.amount))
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
                    Button("Run sample local scan") {
                        store.enqueueSampleScan()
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
    @State private var date: Date
    @State private var spendingTreatment: BillSpendingTreatment

    init(item: ReviewQueueItem) {
        self.item = item
        _name = State(initialValue: item.proposal.merchantOrPayee ?? "")
        _amount = State(initialValue: item.proposal.amount.map { "\($0.amount)" } ?? "")
        _date = State(initialValue: item.proposal.dueDate ?? item.proposal.occurredAt ?? Date())
        _spendingTreatment = State(initialValue: item.proposal.billSpendingTreatment ?? .countsAsBill)
    }

    var body: some View {
        Form {
            Section("Detected Record") {
                StatRow(title: "Type", value: item.proposal.kind.rawValue.capitalized)
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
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
                Section("Privacy") {
                    Text("Budget records are local-first. Email and AI proposals require review before they affect Safe to Spend.")
                    Toggle("AI-assisted parsing", isOn: Binding(
                        get: { store.state.aiParsingSettings.isEnabled },
                        set: { store.setAIParsingEnabled($0) }
                    ))
                }

                Section("Gmail") {
                    StatRow(title: "Status", value: gmailStatus)
                    StatRow(title: "Client", value: "Configured")
                    StatRow(title: "Bundle", value: BudgetPalConfiguration.bundleIdentifier)
                    Button("Configure Gmail OAuth") {
                        store.markGmailNeedsConfiguration()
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
            }
            .navigationTitle("Settings")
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
            return "Needs setup: \(error.rawValue)"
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

    var body: some View {
        List {
            Section("Summary") {
                Text(insight.summary)
                Text(insight.detail.explanation)
                    .foregroundStyle(.secondary)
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
}

private struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    @State private var cadence = "Monthly"
    @State private var currencyCode = "USD"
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
                    TextField("Currency", text: $currencyCode)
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
                            currencyCode: currencyCode,
                            remindersEnabled: remindersEnabled,
                            acceptedPrivacy: acceptedPrivacy
                        )
                        dismiss()
                    }
                    .disabled(!acceptedPrivacy || currencyCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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

private struct IncomeFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var income: Income?
    @State private var name: String
    @State private var amount: String
    @State private var date: Date
    @State private var repeatsMonthly: Bool

    init(income: Income? = nil) {
        self.income = income
        _name = State(initialValue: income?.name ?? "")
        _amount = State(initialValue: income.map { "\($0.amount.amount)" } ?? "")
        _date = State(initialValue: income?.receivedDate ?? Date())
        _repeatsMonthly = State(initialValue: income?.recurrence != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Toggle("Repeats monthly", isOn: $repeatsMonthly)
            }
            .navigationTitle(income == nil ? "Add Income" : "Edit Income")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
        }
    }

    private func save() {
        if let income {
            store.updateIncome(id: income.id, name: name, amountText: amount, date: date, repeatsMonthly: repeatsMonthly)
        } else {
            store.addIncome(name: name, amountText: amount, date: date, repeatsMonthly: repeatsMonthly)
        }
        dismiss()
    }
}

private struct BillFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var bill: Bill?
    @State private var name: String
    @State private var amount: String
    @State private var amountType: BillAmountType
    @State private var spendingTreatment: BillSpendingTreatment
    @State private var dueDate: Date
    @State private var isPaid: Bool
    @State private var repeatsMonthly: Bool
    @State private var categoryID: UUID
    @State private var reminderEnabled: Bool

    init(bill: Bill? = nil) {
        self.bill = bill
        _name = State(initialValue: bill?.name ?? "")
        _amount = State(initialValue: bill.map { "\($0.amount.amount)" } ?? "")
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
                reminderEnabled: reminderEnabled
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
                reminderEnabled: reminderEnabled
            )
        }
        dismiss()
    }
}

private struct ExpenseFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var expense: Expense?
    @State private var name: String
    @State private var amount: String
    @State private var date: Date
    @State private var categoryID: UUID
    private var categories: [BudgetCategory]

    init(expense: Expense? = nil, categories: [BudgetCategory]) {
        self.expense = expense
        self.categories = categories
        _name = State(initialValue: expense?.name ?? "")
        _amount = State(initialValue: expense.map { "\($0.amount.amount)" } ?? "")
        _date = State(initialValue: expense?.spentAt ?? Date())
        _categoryID = State(initialValue: expense?.categoryID ?? categories.first?.id ?? UUID())
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Picker("Category", selection: $categoryID) {
                    ForEach(categories) { category in
                        Text(category.name).tag(category.id)
                    }
                }
            }
            .navigationTitle(expense == nil ? "Add Expense" : "Edit Expense")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
        }
    }

    private func save() {
        if let expense {
            store.updateExpense(id: expense.id, name: name, amountText: amount, date: date, categoryID: categoryID)
        } else {
            store.addExpense(name: name, amountText: amount, date: date, categoryID: categoryID)
        }
        dismiss()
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
