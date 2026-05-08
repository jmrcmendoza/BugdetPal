import BudgetPalCore
import Combine
import Foundation

struct BudgetPalLocalState: Codable, Equatable {
    var categories: [BudgetCategory]
    var budgetPeriod: BudgetPeriod
    var income: [Income]
    var bills: [Bill]
    var expenses: [Expense]
    var reviewQueue: ProposedRecordReviewQueue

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
            expenses: [],
            reviewQueue: ProposedRecordReviewQueue()
        )
    }

    private enum CodingKeys: String, CodingKey {
        case categories
        case budgetPeriod
        case income
        case bills
        case expenses
        case reviewQueue
    }

    init(
        categories: [BudgetCategory],
        budgetPeriod: BudgetPeriod,
        income: [Income],
        bills: [Bill],
        expenses: [Expense],
        reviewQueue: ProposedRecordReviewQueue
    ) {
        self.categories = categories
        self.budgetPeriod = budgetPeriod
        self.income = income
        self.bills = bills
        self.expenses = expenses
        self.reviewQueue = reviewQueue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.categories = try container.decode([BudgetCategory].self, forKey: .categories)
        self.budgetPeriod = try container.decode(BudgetPeriod.self, forKey: .budgetPeriod)
        self.income = try container.decode([Income].self, forKey: .income)
        self.bills = try container.decode([Bill].self, forKey: .bills)
        self.expenses = try container.decode([Expense].self, forKey: .expenses)
        self.reviewQueue = try container.decodeIfPresent(
            ProposedRecordReviewQueue.self,
            forKey: .reviewQueue
        ) ?? ProposedRecordReviewQueue()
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

    var pendingReviewItems: [ReviewQueueItem] {
        state.reviewQueue.items.filter { $0.proposal.reviewState == .pending }
    }

    var pendingReviewCount: Int {
        pendingReviewItems.count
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

    func addBill(
        name: String,
        amountText: String,
        amountType: BillAmountType,
        spendingTreatment: BillSpendingTreatment,
        dueDate: Date,
        isPaid: Bool,
        repeatsMonthly: Bool
    ) {
        do {
            let bill = try Bill(
                name: name,
                amount: try money(from: amountText),
                amountType: amountType,
                spendingTreatment: spendingTreatment,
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

    func confirmProposal(
        _ proposalID: UUID,
        spendingTreatment: BillSpendingTreatment? = nil
    ) {
        guard let item = state.reviewQueue.items.first(where: { $0.id == proposalID }),
              let name = item.proposal.merchantOrPayee,
              let amount = item.proposal.amount,
              let date = item.proposal.dueDate ?? item.proposal.occurredAt else {
            lastError = "Could not confirm proposal."
            return
        }

        do {
            let trusted = try state.reviewQueue.confirm(
                proposalID: proposalID,
                input: ProposedRecordConfirmationInput(
                    name: name,
                    amount: amount,
                    date: date,
                    categoryID: categoryID(for: item.proposal),
                    paymentState: item.proposal.paymentState,
                    billAmountType: item.proposal.billAmountType,
                    billSpendingTreatment: spendingTreatment ?? item.proposal.billSpendingTreatment
                )
            )
            save(trusted)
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
