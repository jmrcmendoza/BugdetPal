import BudgetPalCore
import Combine
import Foundation

struct BudgetPalLocalState: Codable, Equatable {
    var categories: [BudgetCategory]
    var budgetPeriod: BudgetPeriod
    var income: [Income]
    var bills: [Bill]
    var expenses: [Expense]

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
            income: [],
            bills: [],
            expenses: []
        )
    }

    private static func fallbackPeriod(now: Date) -> BudgetPeriod {
        try! BudgetPeriod(
            name: "Current Period",
            startDate: now,
            endDate: now.addingTimeInterval(30 * 24 * 60 * 60)
        )
    }
}

@MainActor
final class BudgetPalStore: ObservableObject {
    @Published private(set) var state = BudgetPalLocalState.empty()
    @Published private(set) var lastError: String?

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init() {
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
            today: Date()
        )
    }

    var expenseCategories: [BudgetCategory] {
        state.categories.filter { $0.kind == .expense }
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

    func addIncome(name: String, amountText: String, date: Date, repeatsMonthly: Bool) {
        do {
            let income = try Income(
                name: name,
                amount: try money(from: amountText),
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

    func addBill(name: String, amountText: String, dueDate: Date, isPaid: Bool, repeatsMonthly: Bool) {
        do {
            let bill = try Bill(
                name: name,
                amount: try money(from: amountText),
                dueDate: dueDate,
                paymentState: isPaid ? .paid(on: dueDate) : .unpaid,
                recurrence: repeatsMonthly ? try RecurrenceRule(frequency: .monthly) : nil,
                categoryID: state.categories.first { $0.kind == .bill }?.id
            )
            state.bills.append(bill)
            save()
        } catch {
            lastError = "Could not save bill."
        }
    }

    func addExpense(name: String, amountText: String, date: Date, categoryID: UUID) {
        do {
            let expense = try Expense(
                name: name,
                amount: try money(from: amountText),
                spentAt: date,
                categoryID: categoryID
            )
            state.expenses.append(expense)
            save()
        } catch {
            lastError = "Could not save expense."
        }
    }

    func deleteIncome(at offsets: IndexSet) {
        state.income.removeOffsets(offsets)
        save()
    }

    func deleteBills(at offsets: IndexSet) {
        state.bills.removeOffsets(offsets)
        save()
    }

    func deleteExpenses(at offsets: IndexSet) {
        state.expenses.removeOffsets(offsets)
        save()
    }

    func togglePaidState(for billID: UUID) {
        guard let index = state.bills.firstIndex(where: { $0.id == billID }) else { return }
        switch state.bills[index].paymentState {
        case .unpaid:
            state.bills[index].paymentState = .paid(on: Date())
        case .paid:
            state.bills[index].paymentState = .unpaid
        }
        save()
    }

    func isPaid(_ bill: Bill) -> Bool {
        if case .paid = bill.paymentState { return true }
        return false
    }

    func billSubtitle(_ bill: Bill) -> String {
        let stateLabel = isPaid(bill) ? "Paid" : "Unpaid"
        return "\(stateLabel) · \(shortDate(bill.dueDate))"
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
            try data.write(to: url, options: [.atomic])
            lastError = nil
        } catch {
            lastError = "Could not save local budget data."
        }
    }

    private func storageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base
            .appendingPathComponent("BudgetPal", isDirectory: true)
            .appendingPathComponent("budgetpal-local.json")
    }

    private func money(from text: String) throws -> Money {
        guard let decimal = Decimal(string: text) else {
            throw BudgetPalValidationError.nonPositiveAmount
        }
        return Money(amount: decimal)
    }
}

private extension Array {
    mutating func removeOffsets(_ offsets: IndexSet) {
        for index in offsets.sorted(by: >) {
            remove(at: index)
        }
    }
}
