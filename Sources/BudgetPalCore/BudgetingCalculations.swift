import Foundation

public enum BudgetCalculationError: Error, Equatable {
    case unsupportedRecurrenceDate
}

public struct IncomeOccurrence: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var incomeID: UUID
    public var name: String
    public var amount: Money
    public var receivedDate: Date
    public var categoryID: BudgetCategory.ID?

    public init(income: Income, receivedDate: Date) {
        self.id = "\(income.id.uuidString):\(Self.identifierDate(receivedDate))"
        self.incomeID = income.id
        self.name = income.name
        self.amount = income.amount
        self.receivedDate = receivedDate
        self.categoryID = income.categoryID
    }

    private static func identifierDate(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}

public struct BillOccurrence: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var billID: UUID
    public var name: String
    public var amount: Money
    public var spendingTreatment: BillSpendingTreatment
    public var dueDate: Date
    public var paymentState: PaymentState
    public var categoryID: BudgetCategory.ID?

    public init(bill: Bill, dueDate: Date, paymentState: PaymentState? = nil) {
        self.id = "\(bill.id.uuidString):\(Self.identifierDate(dueDate))"
        self.billID = bill.id
        self.name = bill.name
        self.amount = bill.amount
        self.spendingTreatment = bill.spendingTreatment
        self.dueDate = dueDate
        self.paymentState = paymentState ?? bill.paymentState
        self.categoryID = bill.categoryID
    }

    private static func identifierDate(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}

public enum RecurrenceOccurrenceGenerator {
    public static func incomeOccurrences(
        from income: [Income],
        in period: BudgetPeriod,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> [IncomeOccurrence] {
        income.flatMap { record in
            occurrenceDates(startingAt: record.receivedDate, recurrence: record.recurrence, in: period, calendar: calendar)
                .map { IncomeOccurrence(income: record, receivedDate: $0) }
        }
        .sorted { $0.receivedDate < $1.receivedDate }
    }

    public static func billOccurrences(
        from bills: [Bill],
        in period: BudgetPeriod,
        paymentOverrides: [BillPaymentOverride] = [],
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> [BillOccurrence] {
        bills.flatMap { bill in
            occurrenceDates(startingAt: bill.dueDate, recurrence: bill.recurrence, in: period, calendar: calendar)
                .map { dueDate in
                    let key = BillPaymentOverride.key(billID: bill.id, occurrenceDate: dueDate, calendar: calendar)
                    let override = paymentOverrides.first { $0.id == key }
                    return BillOccurrence(bill: bill, dueDate: dueDate, paymentState: override?.paymentState)
                }
        }
        .sorted { $0.dueDate < $1.dueDate }
    }

    private static func occurrenceDates(
        startingAt startDate: Date,
        recurrence: RecurrenceRule?,
        in period: BudgetPeriod,
        calendar: Calendar
    ) -> [Date] {
        guard let recurrence else {
            return period.contains(startDate) ? [startDate] : []
        }

        var dates: [Date] = []
        var occurrence = startDate
        var safetyCounter = 0
        while occurrence < period.endDate, recurrence.endDate.map({ occurrence <= $0 }) ?? true {
            if period.contains(occurrence) {
                dates.append(occurrence)
            }

            guard let next = nextOccurrence(after: occurrence, recurrence: recurrence, calendar: calendar),
                  next > occurrence else {
                break
            }
            occurrence = next
            safetyCounter += 1

            if safetyCounter > 1_000 {
                break
            }
        }

        return dates
    }

    private static func nextOccurrence(
        after date: Date,
        recurrence: RecurrenceRule,
        calendar: Calendar
    ) -> Date? {
        switch recurrence.frequency {
        case .weekly:
            return calendar.date(byAdding: .day, value: 7 * recurrence.interval, to: date)
        case .biweekly:
            return calendar.date(byAdding: .day, value: 14 * recurrence.interval, to: date)
        case .monthly:
            return calendar.date(byAdding: .month, value: recurrence.interval, to: date)
        case .yearly:
            return calendar.date(byAdding: .year, value: recurrence.interval, to: date)
        }
    }
}

public struct SafeToSpendResult: Codable, Equatable, Sendable {
    public var periodIncome: Money
    public var periodExpenses: Money
    public var unpaidBills: Money
    public var paidBills: Money
    public var safeToSpend: Money
    public var upcomingUnpaidBills: [BillOccurrence]

    public init(
        periodIncome: Money,
        periodExpenses: Money,
        unpaidBills: Money,
        paidBills: Money,
        safeToSpend: Money,
        upcomingUnpaidBills: [BillOccurrence]
    ) {
        self.periodIncome = periodIncome
        self.periodExpenses = periodExpenses
        self.unpaidBills = unpaidBills
        self.paidBills = paidBills
        self.safeToSpend = safeToSpend
        self.upcomingUnpaidBills = upcomingUnpaidBills
    }
}

public enum SafeToSpendCalculator {
    public static func calculate(
        income: [Income],
        bills: [Bill],
        expenses: [Expense],
        period: BudgetPeriod,
        today: Date,
        paymentOverrides: [BillPaymentOverride] = [],
        currencyCode: String = "USD",
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> SafeToSpendResult {
        let incomeOccurrences = RecurrenceOccurrenceGenerator.incomeOccurrences(
            from: income,
            in: period,
            calendar: calendar
        )
        let billOccurrences = RecurrenceOccurrenceGenerator.billOccurrences(
            from: bills,
            in: period,
            paymentOverrides: paymentOverrides,
            calendar: calendar
        )
        let periodExpenses = expenses.filter { period.contains($0.spentAt) }

        let incomeTotal = sumMoney(incomeOccurrences.map(\.amount), currencyCode: currencyCode)
        let expenseTotal = sumMoney(periodExpenses.map(\.amount), currencyCode: currencyCode)
        let unpaidBillOccurrences = billOccurrences.filter { $0.paymentState == .unpaid }
        let paidBillOccurrences = billOccurrences.filter {
            if case .paid = $0.paymentState { return true }
            return false
        }
        let countedUnpaidBillOccurrences = unpaidBillOccurrences.filter(\.spendingTreatment.countsInSafeToSpend)
        let countedPaidBillOccurrences = paidBillOccurrences.filter(\.spendingTreatment.countsInSafeToSpend)
        let unpaidBillTotal = sumMoney(countedUnpaidBillOccurrences.map(\.amount), currencyCode: currencyCode)
        let paidBillTotal = sumMoney(countedPaidBillOccurrences.map(\.amount), currencyCode: currencyCode)
        let safeToSpend = incomeTotal.amount - expenseTotal.amount - unpaidBillTotal.amount

        return SafeToSpendResult(
            periodIncome: incomeTotal,
            periodExpenses: expenseTotal,
            unpaidBills: unpaidBillTotal,
            paidBills: paidBillTotal,
            safeToSpend: Money(amount: safeToSpend, currencyCode: currencyCode),
            upcomingUnpaidBills: unpaidBillOccurrences.filter { $0.dueDate >= today }.sorted { $0.dueDate < $1.dueDate }
        )
    }

    private static func sumMoney(_ values: [Money], currencyCode: String) -> Money {
        Money(
            amount: values
                .filter { $0.currencyCode == currencyCode }
                .map(\.amount)
                .reduce(Decimal(0), +),
            currencyCode: currencyCode
        )
    }
}

public enum DefaultBudgetCategories {
    public static func all() throws -> [BudgetCategory] {
        [
            try BudgetCategory(id: UUID(uuidString: "00000000-0000-0000-0000-00000000c001")!, name: "Income", kind: .income),
            try BudgetCategory(id: UUID(uuidString: "00000000-0000-0000-0000-00000000c002")!, name: "Housing", kind: .bill),
            try BudgetCategory(id: UUID(uuidString: "00000000-0000-0000-0000-00000000c003")!, name: "Utilities", kind: .bill),
            try BudgetCategory(id: UUID(uuidString: "00000000-0000-0000-0000-00000000c004")!, name: "Groceries", kind: .expense),
            try BudgetCategory(id: UUID(uuidString: "00000000-0000-0000-0000-00000000c005")!, name: "Transport", kind: .expense),
            try BudgetCategory(id: UUID(uuidString: "00000000-0000-0000-0000-00000000c006")!, name: "Shopping", kind: .expense)
        ]
    }
}
