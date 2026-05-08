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
