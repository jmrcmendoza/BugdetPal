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

private struct RootView: View {
    @EnvironmentObject private var store: BudgetPalStore

    var body: some View {
        TabView {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "gauge.with.dots.needle.33percent")
                }

            RecordsView()
                .tabItem {
                    Label("Records", systemImage: "list.bullet.rectangle")
                }
        }
        .onAppear {
            store.load()
        }
    }
}

private struct DashboardView: View {
    @EnvironmentObject private var store: BudgetPalStore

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
                    }
                    .padding(.vertical, 6)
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
                                Text(store.money(bill.amount))
                            }
                        }
                    }
                }
            }
            .navigationTitle("BudgetPal")
        }
    }
}

private struct RecordsView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var showingIncomeForm = false
    @State private var showingBillForm = false
    @State private var showingExpenseForm = false

    var body: some View {
        NavigationStack {
            List {
                Section("Income") {
                    ForEach(store.state.income) { income in
                        RecordRow(title: income.name, subtitle: store.shortDate(income.receivedDate), amount: store.money(income.amount))
                    }
                    .onDelete { store.deleteIncome(at: $0) }
                }

                Section("Bills") {
                    ForEach(store.state.bills) { bill in
                        HStack {
                            RecordRow(title: bill.name, subtitle: store.billSubtitle(bill), amount: store.money(bill.amount))
                            Spacer()
                            Button {
                                store.togglePaidState(for: bill.id)
                            } label: {
                                Image(systemName: store.isPaid(bill) ? "checkmark.circle.fill" : "circle")
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.isPaid(bill) ? "Mark unpaid" : "Mark paid")
                        }
                    }
                    .onDelete { store.deleteBills(at: $0) }
                }

                Section("Expenses") {
                    ForEach(store.state.expenses) { expense in
                        RecordRow(title: expense.name, subtitle: store.shortDate(expense.spentAt), amount: store.money(expense.amount))
                    }
                    .onDelete { store.deleteExpenses(at: $0) }
                }
            }
            .navigationTitle("Records")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        showingIncomeForm = true
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                    .accessibilityLabel("Add income")

                    Menu {
                        Button("Bill") { showingBillForm = true }
                        Button("Expense") { showingExpenseForm = true }
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("Add record")
                }
            }
            .sheet(isPresented: $showingIncomeForm) {
                IncomeFormView()
            }
            .sheet(isPresented: $showingBillForm) {
                BillFormView()
            }
            .sheet(isPresented: $showingExpenseForm) {
                ExpenseFormView(categories: store.expenseCategories)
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
    @State private var name = ""
    @State private var amount = ""
    @State private var date = Date()
    @State private var repeatsMonthly = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Toggle("Repeats monthly", isOn: $repeatsMonthly)
            }
            .navigationTitle("Add Income")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.addIncome(name: name, amountText: amount, date: date, repeatsMonthly: repeatsMonthly)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || Decimal(string: amount) == nil)
                }
            }
        }
    }
}

private struct BillFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    @State private var name = ""
    @State private var amount = ""
    @State private var dueDate = Date()
    @State private var isPaid = false
    @State private var repeatsMonthly = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
                DatePicker("Due Date", selection: $dueDate, displayedComponents: .date)
                Toggle("Paid", isOn: $isPaid)
                Toggle("Repeats monthly", isOn: $repeatsMonthly)
            }
            .navigationTitle("Add Bill")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.addBill(name: name, amountText: amount, dueDate: dueDate, isPaid: isPaid, repeatsMonthly: repeatsMonthly)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || Decimal(string: amount) == nil)
                }
            }
        }
    }
}

private struct ExpenseFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    @State private var name = ""
    @State private var amount = ""
    @State private var date = Date()
    @State private var categoryID: UUID
    private var categories: [BudgetCategory]

    init(categories: [BudgetCategory]) {
        self.categories = categories
        _categoryID = State(initialValue: categories.first?.id ?? UUID())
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
            .navigationTitle("Add Expense")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.addExpense(name: name, amountText: amount, date: date, categoryID: categoryID)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || Decimal(string: amount) == nil || categories.isEmpty)
                }
            }
        }
    }
}
