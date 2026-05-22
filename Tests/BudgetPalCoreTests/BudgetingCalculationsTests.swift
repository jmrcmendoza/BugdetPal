import XCTest
@testable import BudgetPalCore

final class BudgetingCalculationsTests: XCTestCase {
    func testSafeToSpendUsesTrustedPeriodRecordsAndPaidState() throws {
        let period = try may2026Period()
        let categories = try DefaultBudgetCategories.all()
        let incomeCategory = try XCTUnwrap(categories.first { $0.kind == .income })
        let billCategory = try XCTUnwrap(categories.first { $0.kind == .bill })
        let expenseCategory = try XCTUnwrap(categories.first { $0.kind == .expense })

        let result = SafeToSpendCalculator.calculate(
            income: [
                try Income(
                    name: "Paycheck",
                    amount: Money(amount: 2_500),
                    receivedDate: try date("2026-05-01T00:00:00Z"),
                    categoryID: incomeCategory.id
                )
            ],
            bills: [
                try Bill(
                    name: "Rent",
                    amount: Money(amount: 1_000),
                    dueDate: try date("2026-05-03T00:00:00Z"),
                    paymentState: .paid(on: try date("2026-05-03T00:00:00Z")),
                    categoryID: billCategory.id
                ),
                try Bill(
                    name: "Electric",
                    amount: Money(amount: 150),
                    dueDate: try date("2026-05-10T00:00:00Z"),
                    paymentState: .unpaid,
                    categoryID: billCategory.id
                )
            ],
            expenses: [
                try Expense(
                    name: "Market",
                    amount: Money(amount: 75),
                    spentAt: try date("2026-05-04T00:00:00Z"),
                    categoryID: expenseCategory.id
                )
            ],
            period: period,
            today: try date("2026-05-08T00:00:00Z")
        )

        XCTAssertEqual(result.periodIncome, Money(amount: 2_500))
        XCTAssertEqual(result.periodExpenses, Money(amount: 75))
        XCTAssertEqual(result.unpaidBills, Money(amount: 150))
        XCTAssertEqual(result.paidBills, Money(amount: 1_000))
        XCTAssertEqual(result.safeToSpend, Money(amount: 2_275))
        XCTAssertEqual(result.upcomingUnpaidBills.map(\.name), ["Electric"])
    }

    func testSafeToSpendConvertsUSDRecordsToHomeCurrencyWhenRateExists() throws {
        let period = try may2026Period()
        let expenseCategory = try XCTUnwrap(try DefaultBudgetCategories.all().first { $0.kind == .expense })
        let result = SafeToSpendCalculator.calculate(
            income: [
                try Income(
                    name: "Paycheck",
                    amount: Money(amount: 10_000, currencyCode: "PHP"),
                    receivedDate: try date("2026-05-01T00:00:00Z")
                )
            ],
            bills: [],
            expenses: [
                try Expense(
                    name: "USD purchase",
                    amount: Money(amount: 10, currencyCode: "USD"),
                    spentAt: try date("2026-05-04T00:00:00Z"),
                    categoryID: expenseCategory.id
                )
            ],
            period: period,
            today: try date("2026-05-08T00:00:00Z"),
            currencyCode: "PHP",
            exchangeRates: ExchangeRateCache(rates: [
                ExchangeRate(baseCurrencyCode: "USD", quoteCurrencyCode: "PHP", rate: 56)
            ])
        )

        XCTAssertEqual(result.periodExpenses, Money(amount: 560, currencyCode: "PHP"))
        XCTAssertEqual(result.safeToSpend, Money(amount: 9_440, currencyCode: "PHP"))
        XCTAssertEqual(result.conversionWarnings, [])
    }

    func testSafeToSpendExcludesForeignAmountsWhenRateIsMissing() throws {
        let period = try may2026Period()
        let expenseCategory = try XCTUnwrap(try DefaultBudgetCategories.all().first { $0.kind == .expense })
        let result = SafeToSpendCalculator.calculate(
            income: [
                try Income(
                    name: "Paycheck",
                    amount: Money(amount: 10_000, currencyCode: "PHP"),
                    receivedDate: try date("2026-05-01T00:00:00Z")
                )
            ],
            bills: [],
            expenses: [
                try Expense(
                    name: "USD purchase",
                    amount: Money(amount: 10, currencyCode: "USD"),
                    spentAt: try date("2026-05-04T00:00:00Z"),
                    categoryID: expenseCategory.id
                )
            ],
            period: period,
            today: try date("2026-05-08T00:00:00Z"),
            currencyCode: "PHP"
        )

        XCTAssertEqual(result.periodExpenses, Money(amount: 0, currencyCode: "PHP"))
        XCTAssertEqual(result.safeToSpend, Money(amount: 10_000, currencyCode: "PHP"))
        XCTAssertEqual(result.conversionWarnings, [.missingRate(from: "USD", to: "PHP")])
    }

    func testRecurrenceExpansionCreatesPeriodOccurrences() throws {
        let period = try may2026Period()
        let monthly = try RecurrenceRule(frequency: .monthly)
        let weekly = try RecurrenceRule(frequency: .weekly, endDate: try date("2026-05-20T00:00:00Z"))

        let income = try Income(
            name: "Salary",
            amount: Money(amount: 1_200),
            receivedDate: try date("2026-04-15T00:00:00Z"),
            recurrence: monthly
        )
        let bill = try Bill(
            name: "Therapy",
            amount: Money(amount: 80),
            dueDate: try date("2026-05-01T00:00:00Z"),
            recurrence: weekly
        )

        let incomeOccurrences = RecurrenceOccurrenceGenerator.incomeOccurrences(from: [income], in: period)
        let billOccurrences = RecurrenceOccurrenceGenerator.billOccurrences(from: [bill], in: period)

        XCTAssertEqual(incomeOccurrences.map { isoDate($0.receivedDate) }, ["2026-05-15"])
        XCTAssertEqual(
            billOccurrences.map { isoDate($0.dueDate) },
            ["2026-05-01", "2026-05-08", "2026-05-15"]
        )
    }

    func testVariableIncomeOccurrenceUsesEstimateUntilActualOverrideExists() throws {
        let period = try may2026Period()
        let incomeID = UUID(uuidString: "00000000-0000-0000-0000-000000000811")!
        let income = try Income(
            id: incomeID,
            name: "Commission",
            amount: Money(amount: 1_000),
            amountType: .variableEstimate,
            receivedDate: try date("2026-04-15T00:00:00Z"),
            recurrence: try RecurrenceRule(frequency: .monthly)
        )

        let occurrences = RecurrenceOccurrenceGenerator.incomeOccurrences(from: [income], in: period)

        XCTAssertEqual(occurrences.map(\.amount), [Money(amount: 1_000)])
        XCTAssertEqual(occurrences.map(\.isActualAmount), [false])
    }

    func testVariableIncomeActualOverrideAppliesToOnlyThatMonth() throws {
        let period = try may2026Period()
        let incomeID = UUID(uuidString: "00000000-0000-0000-0000-000000000812")!
        let income = try Income(
            id: incomeID,
            name: "Commission",
            amount: Money(amount: 1_000),
            amountType: .variableEstimate,
            receivedDate: try date("2026-04-15T00:00:00Z"),
            recurrence: try RecurrenceRule(frequency: .monthly)
        )
        let override = IncomeAmountOverride(
            incomeID: incomeID,
            occurrenceDate: try date("2026-05-15T00:00:00Z"),
            actualAmount: Money(amount: 1_350)
        )

        let mayOccurrences = RecurrenceOccurrenceGenerator.incomeOccurrences(
            from: [income],
            in: period,
            amountOverrides: [override]
        )
        let juneOccurrences = RecurrenceOccurrenceGenerator.incomeOccurrences(
            from: [income],
            in: try BudgetPeriod(
                name: "June 2026",
                startDate: try date("2026-06-01T00:00:00Z"),
                endDate: try date("2026-07-01T00:00:00Z")
            ),
            amountOverrides: [override]
        )

        XCTAssertEqual(mayOccurrences.map(\.amount), [Money(amount: 1_350)])
        XCTAssertEqual(mayOccurrences.map(\.isActualAmount), [true])
        XCTAssertEqual(juneOccurrences.map(\.amount), [Money(amount: 1_000)])
        XCTAssertEqual(income.amount, Money(amount: 1_000))
    }

    func testSafeToSpendUsesVariableIncomeActualOverride() throws {
        let period = try may2026Period()
        let incomeID = UUID(uuidString: "00000000-0000-0000-0000-000000000813")!
        let income = try Income(
            id: incomeID,
            name: "Commission",
            amount: Money(amount: 1_000),
            amountType: .variableEstimate,
            receivedDate: try date("2026-05-15T00:00:00Z")
        )
        let override = IncomeAmountOverride(
            incomeID: incomeID,
            occurrenceDate: try date("2026-05-15T00:00:00Z"),
            actualAmount: Money(amount: 1_250)
        )

        let result = SafeToSpendCalculator.calculate(
            income: [income],
            bills: [],
            expenses: [],
            period: period,
            today: try date("2026-05-01T00:00:00Z"),
            incomeAmountOverrides: [override]
        )

        XCTAssertEqual(result.periodIncome, Money(amount: 1_250))
        XCTAssertEqual(result.safeToSpend, Money(amount: 1_250))
        XCTAssertEqual(income.amount, Money(amount: 1_000))
    }

    func testCreditCardSettlementDoesNotDoubleCountTrackedExpenses() throws {
        let period = try may2026Period()
        let expenseCategory = try XCTUnwrap(try DefaultBudgetCategories.all().first { $0.kind == .expense })

        let result = SafeToSpendCalculator.calculate(
            income: [
                try Income(
                    name: "Paycheck",
                    amount: Money(amount: 2_000),
                    receivedDate: try date("2026-05-01T00:00:00Z")
                )
            ],
            bills: [
                try Bill(
                    name: "Credit Card",
                    amount: Money(amount: 500),
                    amountType: .variableEstimate,
                    spendingTreatment: .expensesTrackedSeparately,
                    dueDate: try date("2026-05-25T00:00:00Z"),
                    paymentState: .unpaid,
                    recurrence: try RecurrenceRule(frequency: .monthly)
                )
            ],
            expenses: [
                try Expense(
                    name: "Card purchase",
                    amount: Money(amount: 500),
                    spentAt: try date("2026-05-05T00:00:00Z"),
                    categoryID: expenseCategory.id
                )
            ],
            period: period,
            today: try date("2026-05-08T00:00:00Z")
        )

        XCTAssertEqual(result.periodExpenses, Money(amount: 500))
        XCTAssertEqual(result.unpaidBills, .zero)
        XCTAssertEqual(result.safeToSpend, Money(amount: 1_500))
        XCTAssertEqual(result.upcomingUnpaidBills.map(\.name), ["Credit Card"])
    }

    func testRecurringBillPaymentOverrideAppliesToSingleOccurrence() throws {
        let period = try may2026Period()
        let billID = UUID(uuidString: "00000000-0000-0000-0000-000000000911")!
        let bill = try Bill(
            id: billID,
            name: "Rent",
            amount: Money(amount: 900),
            dueDate: try date("2026-05-01T00:00:00Z"),
            paymentState: .unpaid,
            recurrence: try RecurrenceRule(frequency: .weekly)
        )
        let override = BillPaymentOverride(
            billID: billID,
            occurrenceDate: try date("2026-05-08T00:00:00Z"),
            paymentState: .paid(on: try date("2026-05-08T00:00:00Z"))
        )

        let result = SafeToSpendCalculator.calculate(
            income: [],
            bills: [bill],
            expenses: [],
            period: period,
            today: try date("2026-05-01T00:00:00Z"),
            paymentOverrides: [override]
        )

        XCTAssertEqual(result.unpaidBills, Money(amount: 3_600))
        XCTAssertEqual(result.paidBills, Money(amount: 900))
        XCTAssertEqual(result.upcomingUnpaidBills.map { isoDate($0.dueDate) }, [
            "2026-05-01",
            "2026-05-15",
            "2026-05-22",
            "2026-05-29"
        ])
    }

    func testForecastDoesNotDoubleCountFutureIncome() throws {
        let period = try may2026Period()
        let forecast = AdvancedBudgetingInsightGenerator.makeSafeToSpendForecast(
            income: [
                try Income(
                    name: "Future paycheck",
                    amount: Money(amount: 1_000),
                    receivedDate: try date("2026-05-20T00:00:00Z")
                )
            ],
            bills: [],
            expenses: [],
            context: BudgetInsightGenerationContext(
                currentPeriod: period,
                today: try date("2026-05-08T00:00:00Z"),
                forecastHorizonDays: 14
            )
        )

        XCTAssertEqual(forecast.incomeIncluded, Money(amount: 1_000))
        XCTAssertEqual(forecast.currentPeriodSafeToSpend, Money(amount: 1_000))
        XCTAssertEqual(forecast.projectedMinimumSafeToSpend, Money(amount: 0))
        XCTAssertEqual(forecast.projectedEndSafeToSpend, Money(amount: 1_000))
    }

    func testDefaultCategoriesProvideMVPAssignments() throws {
        let categories = try DefaultBudgetCategories.all()

        XCTAssertTrue(categories.contains { $0.name == "Income" && $0.kind == .income })
        XCTAssertTrue(categories.contains { $0.name == "Housing" && $0.kind == .bill })
        XCTAssertTrue(categories.contains { $0.name == "Groceries" && $0.kind == .expense })
    }

    private func may2026Period() throws -> BudgetPeriod {
        try BudgetPeriod(
            name: "May 2026",
            startDate: try date("2026-05-01T00:00:00Z"),
            endDate: try date("2026-06-01T00:00:00Z")
        )
    }

    private func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }

    private func isoDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: date)
    }
}
