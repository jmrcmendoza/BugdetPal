import XCTest
@testable import BudgetPalCore

final class AdvancedBudgetingInsightsTests: XCTestCase {
    func testGeneratesDeterministicInsightsFromTrustedRecords() throws {
        let fixture = try InsightFixture()

        let insights = AdvancedBudgetingInsightGenerator.generateInsights(
            income: fixture.income,
            bills: fixture.bills,
            expenses: fixture.expenses,
            categories: fixture.categories,
            context: fixture.context,
            settings: BudgetInsightSettings(cashCrunchThreshold: 200)
        )

        let insightTypes = Set(insights.map(\.type))
        XCTAssertTrue(insightTypes.contains(.spendingTrend))
        XCTAssertTrue(insightTypes.contains(.billIncrease))
        XCTAssertTrue(insightTypes.contains(.cashCrunchWarning))
        XCTAssertTrue(insightTypes.contains(.categoryBudgetSuggestion))
        XCTAssertTrue(insightTypes.contains(.recurringChargeInsight))
        XCTAssertTrue(insightTypes.contains(.safeToSpendForecast))
        XCTAssertTrue(insightTypes.contains(.unusualSpending))
        XCTAssertTrue(insightTypes.contains(.notificationSuggestion))

        XCTAssertTrue(insights.allSatisfy { !$0.detail.changesFinancialState })
        XCTAssertTrue(insights.allSatisfy { !$0.detail.sourceRecords.isEmpty })
        XCTAssertEqual(
            insights.first { $0.type == .billIncrease }?.detail.sourceRecords.map(\.kind),
            [.bill, .bill]
        )
    }

    func testUserSettingsDisableInsightTypesAndNotificationSuggestions() throws {
        let fixture = try InsightFixture()
        let settings = BudgetInsightSettings(
            enabledTypes: [.safeToSpendForecast, .notificationSuggestion],
            allowNotificationSuggestions: false
        )

        let insights = AdvancedBudgetingInsightGenerator.generateInsights(
            income: fixture.income,
            bills: fixture.bills,
            expenses: fixture.expenses,
            categories: fixture.categories,
            context: fixture.context,
            settings: settings
        )

        XCTAssertEqual(insights.map(\.type), [.safeToSpendForecast])
    }

    func testSafeToSpendForecastUsesTrustedStructuredRecordsOnly() throws {
        let fixture = try InsightFixture()

        let forecast = AdvancedBudgetingInsightGenerator.makeSafeToSpendForecast(
            income: fixture.income,
            bills: fixture.bills,
            expenses: fixture.expenses,
            context: fixture.context
        )

        XCTAssertEqual(forecast.incomeIncluded, Money(amount: 1_600))
        XCTAssertEqual(forecast.expensesIncluded, Money(amount: 1_130))
        XCTAssertEqual(forecast.unpaidBillsIncluded, Money(amount: 700))
        XCTAssertEqual(forecast.currentPeriodSafeToSpend, Money(amount: -230))
        XCTAssertEqual(forecast.projectedMinimumSafeToSpend, Money(amount: -230))
        XCTAssertEqual(Self.day(forecast.projectedMinimumDate), "2026-05-10")
        XCTAssertEqual(forecast.projectedEndSafeToSpend, Money(amount: -230))
        XCTAssertEqual(forecast.status, .risk)
        XCTAssertFalse(forecast.projectionPoints.isEmpty)
        XCTAssertEqual(forecast.upcomingImpacts.map(\.title), ["Rent", "Electric"])
    }

    func testForecastTimelineIncludesFutureIncomeAndUnpaidBillDips() throws {
        let period = try Self.period()
        let forecast = AdvancedBudgetingInsightGenerator.makeSafeToSpendForecast(
            income: [
                try Income(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000501")!,
                    name: "Salary",
                    amount: Money(amount: 1_000),
                    receivedDate: try Self.date("2026-05-10T00:00:00Z")
                )
            ],
            bills: [
                try Bill(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000601")!,
                    name: "Internet",
                    amount: Money(amount: 400),
                    dueDate: try Self.date("2026-05-12T00:00:00Z"),
                    paymentState: .unpaid
                )
            ],
            expenses: [
                try Expense(
                    name: "Groceries",
                    amount: Money(amount: 100),
                    spentAt: try Self.date("2026-05-09T00:00:00Z"),
                    categoryID: UUID(uuidString: "00000000-0000-0000-0000-000000000901")!
                )
            ],
            context: BudgetInsightGenerationContext(
                currentPeriod: period,
                today: try Self.date("2026-05-08T00:00:00Z"),
                forecastHorizonDays: 6
            )
        )

        XCTAssertEqual(forecast.projectionPoints.map { Self.day($0.date) }, [
            "2026-05-08",
            "2026-05-09",
            "2026-05-10",
            "2026-05-11",
            "2026-05-12",
            "2026-05-13",
            "2026-05-14"
        ])
        XCTAssertEqual(forecast.projectionPoints.map { $0.projectedSafeToSpend.amount }, [
            Decimal(0),
            Decimal(-100),
            Decimal(900),
            Decimal(900),
            Decimal(500),
            Decimal(500),
            Decimal(500)
        ])
        XCTAssertEqual(
            forecast.upcomingImpacts.map { $0.kind },
            [
                SafeToSpendForecastImpactKind.expense,
                SafeToSpendForecastImpactKind.income,
                SafeToSpendForecastImpactKind.bill
            ]
        )
        XCTAssertEqual(forecast.projectedMinimumSafeToSpend, Money(amount: -100))
        XCTAssertEqual(Self.day(forecast.projectedMinimumDate), "2026-05-09")
        XCTAssertEqual(forecast.status, SafeToSpendForecastStatus.risk)
    }

    func testForecastExcludesPaidBillsFromUpcomingImpacts() throws {
        let period = try Self.period()
        let paidBillID = UUID(uuidString: "00000000-0000-0000-0000-000000000701")!
        let forecast = AdvancedBudgetingInsightGenerator.makeSafeToSpendForecast(
            income: [],
            bills: [
                try Bill(
                    id: paidBillID,
                    name: "Already paid",
                    amount: Money(amount: 300),
                    dueDate: try Self.date("2026-05-12T00:00:00Z"),
                    paymentState: .unpaid
                )
            ],
            expenses: [],
            context: BudgetInsightGenerationContext(
                currentPeriod: period,
                today: try Self.date("2026-05-08T00:00:00Z"),
                forecastHorizonDays: 6,
                paymentOverrides: [
                    BillPaymentOverride(
                        billID: paidBillID,
                        occurrenceDate: try Self.date("2026-05-12T00:00:00Z"),
                        paymentState: .paid(on: try Self.date("2026-05-07T00:00:00Z"))
                    )
                ]
            )
        )

        XCTAssertTrue(forecast.upcomingImpacts.isEmpty)
        XCTAssertTrue(forecast.projectionPoints.allSatisfy { $0.projectedSafeToSpend == Money(amount: 0) })
    }

    func testForecastUsesRecurringRecordsAndIncomeActualOverrides() throws {
        let period = try Self.period()
        let incomeID = UUID(uuidString: "00000000-0000-0000-0000-000000000801")!
        let overrideDate = try Self.date("2026-05-15T00:00:00Z")
        let forecast = AdvancedBudgetingInsightGenerator.makeSafeToSpendForecast(
            income: [
                try Income(
                    id: incomeID,
                    name: "Variable pay",
                    amount: Money(amount: 500),
                    amountType: .variableEstimate,
                    receivedDate: try Self.date("2026-05-01T00:00:00Z"),
                    recurrence: try RecurrenceRule(frequency: .biweekly)
                )
            ],
            bills: [],
            expenses: [],
            context: BudgetInsightGenerationContext(
                currentPeriod: period,
                today: try Self.date("2026-05-08T00:00:00Z"),
                forecastHorizonDays: 10,
                incomeAmountOverrides: [
                    IncomeAmountOverride(
                        incomeID: incomeID,
                        occurrenceDate: overrideDate,
                        actualAmount: Money(amount: 700)
                    )
                ]
            )
        )

        XCTAssertEqual(forecast.upcomingImpacts.map(\.title), ["Variable pay"])
        XCTAssertEqual(forecast.upcomingImpacts.first?.amount, Money(amount: 700))
        XCTAssertEqual(forecast.projectedEndSafeToSpend, Money(amount: 1_200))
    }

    func testForecastHorizonIsCappedAtBudgetPeriodEnd() throws {
        let period = try BudgetPeriod(
            name: "Short May",
            startDate: try Self.date("2026-05-01T00:00:00Z"),
            endDate: try Self.date("2026-05-11T00:00:00Z")
        )
        let forecast = AdvancedBudgetingInsightGenerator.makeSafeToSpendForecast(
            income: [],
            bills: [],
            expenses: [],
            context: BudgetInsightGenerationContext(
                currentPeriod: period,
                today: try Self.date("2026-05-08T00:00:00Z"),
                forecastHorizonDays: 30
            )
        )

        XCTAssertEqual(Self.day(forecast.horizonEndDate), "2026-05-11")
        XCTAssertEqual(forecast.projectionPoints.map { Self.day($0.date) }, [
            "2026-05-08",
            "2026-05-09",
            "2026-05-10",
            "2026-05-11"
        ])
    }

    func testCategoryAndRecurringInsightsAreLabeledAsProposals() throws {
        let fixture = try InsightFixture()

        let insights = AdvancedBudgetingInsightGenerator.generateInsights(
            income: fixture.income,
            bills: fixture.bills,
            expenses: fixture.expenses,
            categories: fixture.categories,
            context: fixture.context
        )

        XCTAssertEqual(insights.first { $0.type == .categoryBudgetSuggestion }?.detail.isProposal, true)
        XCTAssertEqual(insights.first { $0.type == .recurringChargeInsight }?.detail.isProposal, true)
        XCTAssertEqual(insights.first { $0.type == .notificationSuggestion }?.detail.isProposal, true)
    }

    func testAIBoundaryPolicyForbidsAuthoritativeFinancialChanges() {
        let policy = AdvancedBudgetingAIBoundaryPolicy()

        XCTAssertTrue(policy.deterministicInsightsRequiredBeforeAISummary)
        XCTAssertFalse(policy.aiMayChangeFinancialState)
        XCTAssertFalse(policy.aiMayUseUntrustedProposalsAsFact)
        XCTAssertTrue(policy.forbiddenAdviceAreas.contains("investment"))
        XCTAssertTrue(policy.forbiddenAdviceAreas.contains("professional financial advice"))
    }

    private static func period() throws -> BudgetPeriod {
        try BudgetPeriod(
            name: "May 2026",
            startDate: date("2026-05-01T00:00:00Z"),
            endDate: date("2026-06-01T00:00:00Z")
        )
    }

    private static func date(_ string: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: string))
    }

    private static func day(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: date)
    }

    private struct InsightFixture {
        var categories: [BudgetCategory]
        var income: [Income]
        var bills: [Bill]
        var expenses: [Expense]
        var context: BudgetInsightGenerationContext

        init() throws {
            let groceries = try BudgetCategory(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000101")!,
                name: "Groceries",
                kind: .expense
            )
            let subscriptions = try BudgetCategory(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000102")!,
                name: "Subscriptions",
                kind: .expense
            )
            let utilities = try BudgetCategory(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000103")!,
                name: "Utilities",
                kind: .bill
            )
            categories = [groceries, subscriptions, utilities]

            let mayStart = try Self.date("2026-05-01T00:00:00Z")
            let juneStart = try Self.date("2026-06-01T00:00:00Z")
            let aprilStart = try Self.date("2026-04-01T00:00:00Z")
            let currentPeriod = try BudgetPeriod(name: "May 2026", startDate: mayStart, endDate: juneStart)
            let comparisonPeriod = try BudgetPeriod(name: "April 2026", startDate: aprilStart, endDate: mayStart)
            context = BudgetInsightGenerationContext(
                currentPeriod: currentPeriod,
                comparisonPeriod: comparisonPeriod,
                today: try Self.date("2026-05-08T00:00:00Z"),
                forecastHorizonDays: 14
            )

            income = [
                try Income(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000201")!,
                    name: "Paycheck",
                    amount: Money(amount: 1_600),
                    receivedDate: try Self.date("2026-05-01T00:00:00Z")
                )
            ]

            bills = [
                try Bill(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000301")!,
                    name: "Electric",
                    amount: Money(amount: 100),
                    dueDate: try Self.date("2026-04-10T00:00:00Z"),
                    paymentState: .paid(on: try Self.date("2026-04-10T00:00:00Z")),
                    categoryID: utilities.id
                ),
                try Bill(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000302")!,
                    name: "Electric",
                    amount: Money(amount: 150),
                    dueDate: try Self.date("2026-05-10T00:00:00Z"),
                    paymentState: .unpaid,
                    categoryID: utilities.id
                ),
                try Bill(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000303")!,
                    name: "Rent",
                    amount: Money(amount: 550),
                    dueDate: try Self.date("2026-05-09T00:00:00Z"),
                    paymentState: .unpaid
                )
            ]

            expenses = [
                try Expense(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000401")!,
                    name: "Groceries",
                    amount: Money(amount: 120),
                    spentAt: try Self.date("2026-04-04T00:00:00Z"),
                    categoryID: groceries.id
                ),
                try Expense(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000402")!,
                    name: "Market",
                    amount: Money(amount: 100),
                    spentAt: try Self.date("2026-04-12T00:00:00Z"),
                    categoryID: groceries.id
                ),
                try Expense(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000403")!,
                    name: "StreamPlus",
                    amount: Money(amount: 10),
                    spentAt: try Self.date("2026-03-05T00:00:00Z"),
                    categoryID: subscriptions.id
                ),
                try Expense(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000404")!,
                    name: "StreamPlus",
                    amount: Money(amount: 10),
                    spentAt: try Self.date("2026-04-05T00:00:00Z"),
                    categoryID: subscriptions.id
                ),
                try Expense(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000405")!,
                    name: "StreamPlus",
                    amount: Money(amount: 10),
                    spentAt: try Self.date("2026-05-05T00:00:00Z"),
                    categoryID: subscriptions.id
                ),
                try Expense(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000406")!,
                    name: "Furniture",
                    amount: Money(amount: 1_000),
                    spentAt: try Self.date("2026-05-06T00:00:00Z"),
                    categoryID: groceries.id
                ),
                try Expense(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000407")!,
                    name: "Market",
                    amount: Money(amount: 120),
                    spentAt: try Self.date("2026-05-07T00:00:00Z"),
                    categoryID: groceries.id
                )
            ]
        }

        private static func date(_ string: String) throws -> Date {
            try XCTUnwrap(ISO8601DateFormatter().date(from: string))
        }
    }
}
