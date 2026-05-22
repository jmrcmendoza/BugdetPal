import Foundation

public enum BudgetPalValidationError: Error, Equatable {
    case emptyName
    case nonPositiveAmount
    case invalidBudgetPeriod
    case invalidRecurrenceInterval
}

public enum SupportedCurrency: String, CaseIterable, Codable, Equatable, Sendable, Identifiable {
    case php = "PHP"
    case usd = "USD"

    public var id: String { rawValue }

    public static let defaultHomeCurrency: SupportedCurrency = .php

    public var displayName: String {
        switch self {
        case .php:
            return "Philippine Peso"
        case .usd:
            return "US Dollar"
        }
    }
}

public struct Money: Codable, Equatable, Sendable {
    public var amount: Decimal
    public var currencyCode: String

    public init(amount: Decimal, currencyCode: String = SupportedCurrency.defaultHomeCurrency.rawValue) {
        self.amount = amount
        self.currencyCode = currencyCode.uppercased()
    }

    public static let zero = Money(amount: 0)
}

public enum CategoryKind: String, Codable, Equatable, Sendable {
    case income
    case bill
    case expense
}

public enum CategoryColorToken: String, CaseIterable, Codable, Equatable, Sendable {
    case green
    case blue
    case purple
    case orange
    case yellow
    case teal
    case pink
    case gray
}

public struct BudgetCategory: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: CategoryKind
    public var iconSystemName: String?
    public var colorToken: CategoryColorToken?

    public init(
        id: UUID = UUID(),
        name: String,
        kind: CategoryKind,
        iconSystemName: String? = nil,
        colorToken: CategoryColorToken? = nil
    ) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BudgetPalValidationError.emptyName
        }

        self.id = id
        self.name = name
        self.kind = kind
        self.iconSystemName = iconSystemName
        self.colorToken = colorToken
    }
}

public struct BudgetPeriod: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var startDate: Date
    public var endDate: Date

    public init(
        id: UUID = UUID(),
        name: String,
        startDate: Date,
        endDate: Date
    ) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BudgetPalValidationError.emptyName
        }
        guard startDate < endDate else {
            throw BudgetPalValidationError.invalidBudgetPeriod
        }

        self.id = id
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
    }

    public func contains(_ date: Date) -> Bool {
        startDate <= date && date < endDate
    }
}

public enum PaymentState: Codable, Equatable, Sendable {
    case unpaid
    case paid(on: Date)
}

public enum RecurrenceFrequency: String, Codable, Equatable, Sendable {
    case weekly
    case biweekly
    case monthly
    case yearly
}

public enum BillAmountType: String, Codable, Equatable, Sendable {
    case fixed
    case variableEstimate
}

public enum IncomeAmountType: String, Codable, Equatable, Sendable {
    case fixed
    case variableEstimate
}

public enum BillSpendingTreatment: String, Codable, Equatable, Sendable {
    case countsAsBill
    case expensesTrackedSeparately

    public var countsInSafeToSpend: Bool {
        self == .countsAsBill
    }
}

public struct RecurrenceRule: Codable, Equatable, Sendable {
    public var frequency: RecurrenceFrequency
    public var interval: Int
    public var endDate: Date?

    public init(
        frequency: RecurrenceFrequency,
        interval: Int = 1,
        endDate: Date? = nil
    ) throws {
        guard interval > 0 else {
            throw BudgetPalValidationError.invalidRecurrenceInterval
        }

        self.frequency = frequency
        self.interval = interval
        self.endDate = endDate
    }
}

public struct Income: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var amount: Money
    public var amountType: IncomeAmountType
    public var receivedDate: Date
    public var recurrence: RecurrenceRule?
    public var categoryID: BudgetCategory.ID?

    public init(
        id: UUID = UUID(),
        name: String,
        amount: Money,
        amountType: IncomeAmountType = .fixed,
        receivedDate: Date,
        recurrence: RecurrenceRule? = nil,
        categoryID: BudgetCategory.ID? = nil
    ) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BudgetPalValidationError.emptyName
        }
        guard amount.amount > 0 else {
            throw BudgetPalValidationError.nonPositiveAmount
        }

        self.id = id
        self.name = name
        self.amount = amount
        self.amountType = amountType
        self.receivedDate = receivedDate
        self.recurrence = recurrence
        self.categoryID = categoryID
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case amount
        case amountType
        case receivedDate
        case recurrence
        case categoryID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.amount = try container.decode(Money.self, forKey: .amount)
        self.amountType = try container.decodeIfPresent(IncomeAmountType.self, forKey: .amountType) ?? .fixed
        self.receivedDate = try container.decode(Date.self, forKey: .receivedDate)
        self.recurrence = try container.decodeIfPresent(RecurrenceRule.self, forKey: .recurrence)
        self.categoryID = try container.decodeIfPresent(BudgetCategory.ID.self, forKey: .categoryID)
    }
}

public struct Bill: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var amount: Money
    public var amountType: BillAmountType
    public var spendingTreatment: BillSpendingTreatment
    public var dueDate: Date
    public var paymentState: PaymentState
    public var recurrence: RecurrenceRule?
    public var categoryID: BudgetCategory.ID?

    public init(
        id: UUID = UUID(),
        name: String,
        amount: Money,
        amountType: BillAmountType = .fixed,
        spendingTreatment: BillSpendingTreatment = .countsAsBill,
        dueDate: Date,
        paymentState: PaymentState = .unpaid,
        recurrence: RecurrenceRule? = nil,
        categoryID: BudgetCategory.ID? = nil
    ) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BudgetPalValidationError.emptyName
        }
        guard amount.amount > 0 else {
            throw BudgetPalValidationError.nonPositiveAmount
        }

        self.id = id
        self.name = name
        self.amount = amount
        self.amountType = amountType
        self.spendingTreatment = spendingTreatment
        self.dueDate = dueDate
        self.paymentState = paymentState
        self.recurrence = recurrence
        self.categoryID = categoryID
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case amount
        case amountType
        case spendingTreatment
        case dueDate
        case paymentState
        case recurrence
        case categoryID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.amount = try container.decode(Money.self, forKey: .amount)
        self.amountType = try container.decodeIfPresent(BillAmountType.self, forKey: .amountType) ?? .fixed
        self.spendingTreatment = try container.decodeIfPresent(
            BillSpendingTreatment.self,
            forKey: .spendingTreatment
        ) ?? .countsAsBill
        self.dueDate = try container.decode(Date.self, forKey: .dueDate)
        self.paymentState = try container.decode(PaymentState.self, forKey: .paymentState)
        self.recurrence = try container.decodeIfPresent(RecurrenceRule.self, forKey: .recurrence)
        self.categoryID = try container.decodeIfPresent(BudgetCategory.ID.self, forKey: .categoryID)
    }
}

public struct Expense: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var amount: Money
    public var spentAt: Date
    public var categoryID: BudgetCategory.ID

    public init(
        id: UUID = UUID(),
        name: String,
        amount: Money,
        spentAt: Date,
        categoryID: BudgetCategory.ID
    ) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BudgetPalValidationError.emptyName
        }
        guard amount.amount > 0 else {
            throw BudgetPalValidationError.nonPositiveAmount
        }

        self.id = id
        self.name = name
        self.amount = amount
        self.spentAt = spentAt
        self.categoryID = categoryID
    }
}
