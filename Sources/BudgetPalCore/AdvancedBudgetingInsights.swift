import Foundation

public enum BudgetInsightType: String, CaseIterable, Codable, Equatable, Sendable {
    case spendingTrend
    case billIncrease
    case cashCrunchWarning
    case categoryBudgetSuggestion
    case recurringChargeInsight
    case safeToSpendForecast
    case unusualSpending
    case notificationSuggestion
}

public enum BudgetInsightTone: String, Codable, Equatable, Sendable {
    case informational
    case watch
    case actionSuggested
}

public enum BudgetInsightRecordKind: String, Codable, Equatable, Sendable {
    case income
    case bill
    case expense
    case category
    case budgetPeriod
}

public struct BudgetInsightSource: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var kind: BudgetInsightRecordKind
    public var displayName: String

    public init(id: UUID, kind: BudgetInsightRecordKind, displayName: String) {
        self.id = id
        self.kind = kind
        self.displayName = displayName
    }
}

public struct BudgetInsightDetail: Codable, Equatable, Sendable {
    public var explanation: String
    public var calculationInputs: [String]
    public var sourceRecords: [BudgetInsightSource]
    public var isProposal: Bool
    public var changesFinancialState: Bool

    public init(
        explanation: String,
        calculationInputs: [String],
        sourceRecords: [BudgetInsightSource],
        isProposal: Bool = false,
        changesFinancialState: Bool = false
    ) {
        self.explanation = explanation
        self.calculationInputs = calculationInputs
        self.sourceRecords = sourceRecords
        self.isProposal = isProposal
        self.changesFinancialState = changesFinancialState
    }
}

public struct BudgetInsight: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var type: BudgetInsightType
    public var tone: BudgetInsightTone
    public var title: String
    public var summary: String
    public var generatedAt: Date
    public var detail: BudgetInsightDetail

    public init(
        id: UUID = UUID(),
        type: BudgetInsightType,
        tone: BudgetInsightTone,
        title: String,
        summary: String,
        generatedAt: Date,
        detail: BudgetInsightDetail
    ) {
        self.id = id
        self.type = type
        self.tone = tone
        self.title = title
        self.summary = summary
        self.generatedAt = generatedAt
        self.detail = detail
    }
}

public struct BudgetInsightSettings: Codable, Equatable, Sendable {
    public var enabledTypes: Set<BudgetInsightType>
    public var allowNotificationSuggestions: Bool
    public var spendingTrendIncreaseThreshold: Decimal
    public var billIncreaseThreshold: Decimal
    public var unusualSpendingMultiplier: Decimal
    public var cashCrunchThreshold: Decimal
    public var recurringChargeMinimumOccurrences: Int

    public init(
        enabledTypes: Set<BudgetInsightType> = Set(BudgetInsightType.allCases),
        allowNotificationSuggestions: Bool = true,
        spendingTrendIncreaseThreshold: Decimal = 0.20,
        billIncreaseThreshold: Decimal = 0.10,
        unusualSpendingMultiplier: Decimal = 2,
        cashCrunchThreshold: Decimal = 0,
        recurringChargeMinimumOccurrences: Int = 3
    ) {
        self.enabledTypes = enabledTypes
        self.allowNotificationSuggestions = allowNotificationSuggestions
        self.spendingTrendIncreaseThreshold = spendingTrendIncreaseThreshold
        self.billIncreaseThreshold = billIncreaseThreshold
        self.unusualSpendingMultiplier = unusualSpendingMultiplier
        self.cashCrunchThreshold = cashCrunchThreshold
        self.recurringChargeMinimumOccurrences = max(2, recurringChargeMinimumOccurrences)
    }

    public func isEnabled(_ type: BudgetInsightType) -> Bool {
        enabledTypes.contains(type)
    }
}

public struct BudgetInsightGenerationContext: Codable, Equatable, Sendable {
    public var currentPeriod: BudgetPeriod
    public var comparisonPeriod: BudgetPeriod?
    public var today: Date
    public var forecastHorizonDays: Int
    public var currencyCode: String

    public init(
        currentPeriod: BudgetPeriod,
        comparisonPeriod: BudgetPeriod? = nil,
        today: Date,
        forecastHorizonDays: Int = 14,
        currencyCode: String = "USD"
    ) {
        self.currentPeriod = currentPeriod
        self.comparisonPeriod = comparisonPeriod
        self.today = today
        self.forecastHorizonDays = max(1, forecastHorizonDays)
        self.currencyCode = currencyCode
    }
}

public struct SafeToSpendForecast: Codable, Equatable, Sendable {
    public var asOfDate: Date
    public var horizonEndDate: Date
    public var currentPeriodSafeToSpend: Money
    public var projectedMinimumSafeToSpend: Money
    public var incomeIncluded: Money
    public var expensesIncluded: Money
    public var unpaidBillsIncluded: Money

    public init(
        asOfDate: Date,
        horizonEndDate: Date,
        currentPeriodSafeToSpend: Money,
        projectedMinimumSafeToSpend: Money,
        incomeIncluded: Money,
        expensesIncluded: Money,
        unpaidBillsIncluded: Money
    ) {
        self.asOfDate = asOfDate
        self.horizonEndDate = horizonEndDate
        self.currentPeriodSafeToSpend = currentPeriodSafeToSpend
        self.projectedMinimumSafeToSpend = projectedMinimumSafeToSpend
        self.incomeIncluded = incomeIncluded
        self.expensesIncluded = expensesIncluded
        self.unpaidBillsIncluded = unpaidBillsIncluded
    }
}

public struct AdvancedBudgetingAIBoundaryPolicy: Codable, Equatable, Sendable {
    public var deterministicInsightsRequiredBeforeAISummary: Bool
    public var aiMayChangeFinancialState: Bool
    public var aiMayUseUntrustedProposalsAsFact: Bool
    public var forbiddenAdviceAreas: [String]

    public init(
        deterministicInsightsRequiredBeforeAISummary: Bool = true,
        aiMayChangeFinancialState: Bool = false,
        aiMayUseUntrustedProposalsAsFact: Bool = false,
        forbiddenAdviceAreas: [String] = ["tax", "credit", "investment", "legal", "professional financial advice"]
    ) {
        self.deterministicInsightsRequiredBeforeAISummary = deterministicInsightsRequiredBeforeAISummary
        self.aiMayChangeFinancialState = aiMayChangeFinancialState
        self.aiMayUseUntrustedProposalsAsFact = aiMayUseUntrustedProposalsAsFact
        self.forbiddenAdviceAreas = forbiddenAdviceAreas
    }
}

public enum AdvancedBudgetingInsightGenerator {
    public static func generateInsights(
        income: [Income],
        bills: [Bill],
        expenses: [Expense],
        categories: [BudgetCategory],
        context: BudgetInsightGenerationContext,
        settings: BudgetInsightSettings = BudgetInsightSettings()
    ) -> [BudgetInsight] {
        var insights: [BudgetInsight] = []

        if settings.isEnabled(.spendingTrend),
           let insight = spendingTrendInsight(expenses: expenses, context: context, settings: settings) {
            insights.append(insight)
        }

        if settings.isEnabled(.billIncrease),
           let insight = billIncreaseInsight(bills: bills, context: context, settings: settings) {
            insights.append(insight)
        }

        let forecast = makeSafeToSpendForecast(
            income: income,
            bills: bills,
            expenses: expenses,
            context: context
        )

        if settings.isEnabled(.cashCrunchWarning),
           let insight = cashCrunchInsight(forecast: forecast, context: context, settings: settings, bills: bills) {
            insights.append(insight)
        }

        if settings.isEnabled(.categoryBudgetSuggestion),
           let insight = categoryBudgetSuggestion(expenses: expenses, categories: categories, context: context) {
            insights.append(insight)
        }

        if settings.isEnabled(.recurringChargeInsight),
           let insight = recurringChargeInsight(expenses: expenses, context: context, settings: settings) {
            insights.append(insight)
        }

        if settings.isEnabled(.safeToSpendForecast) {
            insights.append(safeToSpendForecastInsight(forecast: forecast, context: context))
        }

        if settings.isEnabled(.unusualSpending),
           let insight = unusualSpendingInsight(expenses: expenses, context: context, settings: settings) {
            insights.append(insight)
        }

        if settings.isEnabled(.notificationSuggestion),
           settings.allowNotificationSuggestions,
           let insight = notificationSuggestionInsight(bills: bills, context: context) {
            insights.append(insight)
        }

        return insights
    }

    public static func makeSafeToSpendForecast(
        income: [Income],
        bills: [Bill],
        expenses: [Expense],
        context: BudgetInsightGenerationContext
    ) -> SafeToSpendForecast {
        let horizonEndDate = Calendar(identifier: .gregorian).date(
            byAdding: .day,
            value: context.forecastHorizonDays,
            to: context.today
        ) ?? context.currentPeriod.endDate
        let cappedHorizon = min(horizonEndDate, context.currentPeriod.endDate)
        let periodIncome = sumMoney(
            income.filter { context.currentPeriod.contains($0.receivedDate) }.map(\.amount),
            currencyCode: context.currencyCode
        )
        let periodExpenses = sumMoney(
            expenses.filter { context.currentPeriod.contains($0.spentAt) }.map(\.amount),
            currencyCode: context.currencyCode
        )
        let unpaidBills = bills.filter { bill in
            context.currentPeriod.contains(bill.dueDate) && bill.paymentState == .unpaid
        }
        let unpaidBillTotal = sumMoney(unpaidBills.map(\.amount), currencyCode: context.currencyCode)
        let safeToSpend = periodIncome.amount - periodExpenses.amount - unpaidBillTotal.amount
        var projectedMinimum = safeToSpend

        for incomeRecord in income where context.currentPeriod.contains(incomeRecord.receivedDate) && incomeRecord.receivedDate > context.today && incomeRecord.receivedDate <= cappedHorizon && incomeRecord.amount.currencyCode == context.currencyCode {
            projectedMinimum += incomeRecord.amount.amount
        }

        for expense in expenses where context.currentPeriod.contains(expense.spentAt) && expense.spentAt > context.today && expense.spentAt <= cappedHorizon && expense.amount.currencyCode == context.currencyCode {
            projectedMinimum -= expense.amount.amount
        }

        return SafeToSpendForecast(
            asOfDate: context.today,
            horizonEndDate: cappedHorizon,
            currentPeriodSafeToSpend: Money(amount: safeToSpend, currencyCode: context.currencyCode),
            projectedMinimumSafeToSpend: Money(amount: projectedMinimum, currencyCode: context.currencyCode),
            incomeIncluded: periodIncome,
            expensesIncluded: periodExpenses,
            unpaidBillsIncluded: unpaidBillTotal
        )
    }

    private static func spendingTrendInsight(
        expenses: [Expense],
        context: BudgetInsightGenerationContext,
        settings: BudgetInsightSettings
    ) -> BudgetInsight? {
        guard let comparisonPeriod = context.comparisonPeriod else { return nil }
        let currentTotal = sumMoney(
            expenses.filter { context.currentPeriod.contains($0.spentAt) }.map(\.amount),
            currencyCode: context.currencyCode
        )
        let comparisonTotal = sumMoney(
            expenses.filter { comparisonPeriod.contains($0.spentAt) }.map(\.amount),
            currencyCode: context.currencyCode
        )
        guard comparisonTotal.amount > 0 else { return nil }

        let increaseRatio = (currentTotal.amount - comparisonTotal.amount) / comparisonTotal.amount
        guard increaseRatio >= settings.spendingTrendIncreaseThreshold else { return nil }

        return BudgetInsight(
            type: .spendingTrend,
            tone: .watch,
            title: "Spending is running higher",
            summary: "Current period spending is \(percent(increaseRatio)) higher than the comparison period.",
            generatedAt: context.today,
            detail: BudgetInsightDetail(
                explanation: "This compares trusted expenses in the current budget period with trusted expenses in the comparison period.",
                calculationInputs: [
                    "Current expenses: \(money(currentTotal))",
                    "Comparison expenses: \(money(comparisonTotal))",
                    "Increase threshold: \(percent(settings.spendingTrendIncreaseThreshold))"
                ],
                sourceRecords: periodExpenseSources(expenses: expenses, period: context.currentPeriod)
            )
        )
    }

    private static func billIncreaseInsight(
        bills: [Bill],
        context: BudgetInsightGenerationContext,
        settings: BudgetInsightSettings
    ) -> BudgetInsight? {
        let grouped = Dictionary(grouping: bills) { normalized($0.name) }
        for key in grouped.keys.sorted() {
            guard let group = grouped[key] else { continue }
            let sorted = group.sorted { $0.dueDate < $1.dueDate }
            guard let latest = sorted.last(where: { context.currentPeriod.contains($0.dueDate) }) else { continue }
            guard let previous = sorted.last(where: { $0.dueDate < latest.dueDate && $0.amount.currencyCode == latest.amount.currencyCode }) else { continue }
            guard previous.amount.amount > 0 else { continue }

            let increaseRatio = (latest.amount.amount - previous.amount.amount) / previous.amount.amount
            if increaseRatio >= settings.billIncreaseThreshold {
                return BudgetInsight(
                    type: .billIncrease,
                    tone: .watch,
                    title: "\(latest.name) changed",
                    summary: "\(latest.name) is \(percent(increaseRatio)) higher than the prior trusted bill.",
                    generatedAt: context.today,
                    detail: BudgetInsightDetail(
                        explanation: "This compares two trusted bills with the same normalized name.",
                        calculationInputs: [
                            "Latest bill: \(money(latest.amount))",
                            "Prior bill: \(money(previous.amount))",
                            "Increase threshold: \(percent(settings.billIncreaseThreshold))"
                        ],
                        sourceRecords: [
                            BudgetInsightSource(id: latest.id, kind: .bill, displayName: latest.name),
                            BudgetInsightSource(id: previous.id, kind: .bill, displayName: previous.name)
                        ]
                    )
                )
            }
        }

        return nil
    }

    private static func cashCrunchInsight(
        forecast: SafeToSpendForecast,
        context: BudgetInsightGenerationContext,
        settings: BudgetInsightSettings,
        bills: [Bill]
    ) -> BudgetInsight? {
        guard forecast.projectedMinimumSafeToSpend.amount <= settings.cashCrunchThreshold else { return nil }
        let sourceBills = bills.filter { bill in
            context.currentPeriod.contains(bill.dueDate) && bill.paymentState == .unpaid
        }

        return BudgetInsight(
            type: .cashCrunchWarning,
            tone: .actionSuggested,
            title: "Safe to Spend may get tight",
            summary: "Your forecast reaches \(money(forecast.projectedMinimumSafeToSpend)) by \(shortDate(forecast.horizonEndDate)).",
            generatedAt: context.today,
            detail: BudgetInsightDetail(
                explanation: "This forecast uses trusted income, trusted expenses, and unpaid trusted bills in the current budget period.",
                calculationInputs: [
                    "Period income: \(money(forecast.incomeIncluded))",
                    "Period expenses: \(money(forecast.expensesIncluded))",
                    "Unpaid bills: \(money(forecast.unpaidBillsIncluded))",
                    "Cash crunch threshold: \(money(Money(amount: settings.cashCrunchThreshold, currencyCode: context.currencyCode)))"
                ],
                sourceRecords: sourceBills.map { BudgetInsightSource(id: $0.id, kind: .bill, displayName: $0.name) }
            )
        )
    }

    private static func categoryBudgetSuggestion(
        expenses: [Expense],
        categories: [BudgetCategory],
        context: BudgetInsightGenerationContext
    ) -> BudgetInsight? {
        let currentExpenses = expenses.filter { context.currentPeriod.contains($0.spentAt) && $0.amount.currencyCode == context.currencyCode }
        let grouped = Dictionary(grouping: currentExpenses, by: \.categoryID)
        guard let largest = grouped.max(by: { sumMoney($0.value.map(\.amount), currencyCode: context.currencyCode).amount < sumMoney($1.value.map(\.amount), currencyCode: context.currencyCode).amount }) else {
            return nil
        }

        let categoryName = categories.first { $0.id == largest.key }?.name ?? "This category"
        let total = sumMoney(largest.value.map(\.amount), currencyCode: context.currencyCode)

        return BudgetInsight(
            type: .categoryBudgetSuggestion,
            tone: .informational,
            title: "\(categoryName) is your largest category",
            summary: "Consider setting a review target for \(categoryName) based on \(money(total)) in trusted expenses this period.",
            generatedAt: context.today,
            detail: BudgetInsightDetail(
                explanation: "This is a proposal, not an automatic budget change. It identifies the largest trusted expense category in the current period.",
                calculationInputs: [
                    "Category total: \(money(total))",
                    "Expense count: \(largest.value.count)"
                ],
                sourceRecords: largest.value.map { BudgetInsightSource(id: $0.id, kind: .expense, displayName: $0.name) },
                isProposal: true
            )
        )
    }

    private static func recurringChargeInsight(
        expenses: [Expense],
        context: BudgetInsightGenerationContext,
        settings: BudgetInsightSettings
    ) -> BudgetInsight? {
        let grouped = Dictionary(grouping: expenses.filter { $0.amount.currencyCode == context.currencyCode }) { expense in
            [normalized(expense.name), "\(expense.amount.amount)"].joined(separator: ":")
        }

        guard let match = grouped.values
            .filter({ $0.count >= settings.recurringChargeMinimumOccurrences })
            .sorted(by: { $0.count > $1.count })
            .first,
              let first = match.sorted(by: { $0.spentAt < $1.spentAt }).first else {
            return nil
        }

        return BudgetInsight(
            type: .recurringChargeInsight,
            tone: .informational,
            title: "\(first.name) looks recurring",
            summary: "\(first.name) appears \(match.count) times with the same trusted amount.",
            generatedAt: context.today,
            detail: BudgetInsightDetail(
                explanation: "This groups trusted expenses by normalized merchant name and exact amount. It does not create a bill or subscription automatically.",
                calculationInputs: [
                    "Occurrences: \(match.count)",
                    "Amount: \(money(first.amount))",
                    "Minimum occurrences: \(settings.recurringChargeMinimumOccurrences)"
                ],
                sourceRecords: match.map { BudgetInsightSource(id: $0.id, kind: .expense, displayName: $0.name) },
                isProposal: true
            )
        )
    }

    private static func safeToSpendForecastInsight(
        forecast: SafeToSpendForecast,
        context: BudgetInsightGenerationContext
    ) -> BudgetInsight {
        BudgetInsight(
            type: .safeToSpendForecast,
            tone: .informational,
            title: "Safe to Spend forecast",
            summary: "Current Safe to Spend is \(money(forecast.currentPeriodSafeToSpend)); projected minimum is \(money(forecast.projectedMinimumSafeToSpend)).",
            generatedAt: context.today,
            detail: BudgetInsightDetail(
                explanation: "Safe to Spend remains deterministic and is rebuilt from trusted records, not from AI output or cached snapshots.",
                calculationInputs: [
                    "Income: \(money(forecast.incomeIncluded))",
                    "Expenses: \(money(forecast.expensesIncluded))",
                    "Unpaid bills: \(money(forecast.unpaidBillsIncluded))"
                ],
                sourceRecords: [BudgetInsightSource(id: context.currentPeriod.id, kind: .budgetPeriod, displayName: context.currentPeriod.name)]
            )
        )
    }

    private static func unusualSpendingInsight(
        expenses: [Expense],
        context: BudgetInsightGenerationContext,
        settings: BudgetInsightSettings
    ) -> BudgetInsight? {
        let comparisonExpenses = expenses.filter { expense in
            guard let comparisonPeriod = context.comparisonPeriod else { return false }
            return comparisonPeriod.contains(expense.spentAt) && expense.amount.currencyCode == context.currencyCode
        }
        guard !comparisonExpenses.isEmpty else { return nil }

        let average = sumMoney(comparisonExpenses.map(\.amount), currencyCode: context.currencyCode).amount / Decimal(comparisonExpenses.count)
        guard average > 0 else { return nil }
        let threshold = average * settings.unusualSpendingMultiplier
        guard let unusual = expenses
            .filter({ context.currentPeriod.contains($0.spentAt) && $0.amount.currencyCode == context.currencyCode && $0.amount.amount >= threshold })
            .sorted(by: { $0.amount.amount > $1.amount.amount })
            .first else {
            return nil
        }

        return BudgetInsight(
            type: .unusualSpending,
            tone: .watch,
            title: "\(unusual.name) is larger than usual",
            summary: "\(unusual.name) is above the comparison average for trusted expenses.",
            generatedAt: context.today,
            detail: BudgetInsightDetail(
                explanation: "This compares one trusted expense with the average trusted expense amount in the comparison period.",
                calculationInputs: [
                    "Expense: \(money(unusual.amount))",
                    "Comparison average: \(money(Money(amount: average, currencyCode: context.currencyCode)))",
                    "Multiplier: \(settings.unusualSpendingMultiplier)x"
                ],
                sourceRecords: [BudgetInsightSource(id: unusual.id, kind: .expense, displayName: unusual.name)]
            )
        )
    }

    private static func notificationSuggestionInsight(
        bills: [Bill],
        context: BudgetInsightGenerationContext
    ) -> BudgetInsight? {
        let reminderWindowEnd = Calendar(identifier: .gregorian).date(byAdding: .day, value: 7, to: context.today) ?? context.today
        guard let bill = bills
            .filter({ $0.paymentState == .unpaid && $0.dueDate >= context.today && $0.dueDate <= reminderWindowEnd })
            .sorted(by: { $0.dueDate < $1.dueDate })
            .first else {
            return nil
        }

        return BudgetInsight(
            type: .notificationSuggestion,
            tone: .actionSuggested,
            title: "Reminder available for \(bill.name)",
            summary: "\(bill.name) is due by \(shortDate(bill.dueDate)). You can choose whether BudgetPal reminds you.",
            generatedAt: context.today,
            detail: BudgetInsightDetail(
                explanation: "This is a privacy-safe suggestion based only on a trusted unpaid bill. It does not schedule a notification without user action.",
                calculationInputs: [
                    "Due date: \(shortDate(bill.dueDate))",
                    "Reminder window: 7 days"
                ],
                sourceRecords: [BudgetInsightSource(id: bill.id, kind: .bill, displayName: bill.name)],
                isProposal: true
            )
        )
    }

    private static func periodExpenseSources(expenses: [Expense], period: BudgetPeriod) -> [BudgetInsightSource] {
        expenses
            .filter { period.contains($0.spentAt) }
            .map { BudgetInsightSource(id: $0.id, kind: .expense, displayName: $0.name) }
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

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func money(_ value: Money) -> String {
        "\(value.currencyCode) \(value.amount)"
    }

    private static func percent(_ value: Decimal) -> String {
        "\(value * 100)%"
    }

    private static func shortDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: date)
    }
}
