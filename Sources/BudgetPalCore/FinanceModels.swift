import Foundation

public enum BudgetPalValidationError: Error, Equatable {
    case emptyName
    case nonPositiveAmount
    case invalidBudgetPeriod
    case invalidRecurrenceInterval
}

public struct Money: Codable, Equatable, Sendable {
    public var amount: Decimal
    public var currencyCode: String

    public init(amount: Decimal, currencyCode: String = "USD") {
        self.amount = amount
        self.currencyCode = currencyCode
    }

    public static let zero = Money(amount: 0)
}

public enum CategoryKind: String, Codable, Equatable, Sendable {
    case income
    case bill
    case expense
}

public struct BudgetCategory: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: CategoryKind

    public init(
        id: UUID = UUID(),
        name: String,
        kind: CategoryKind
    ) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BudgetPalValidationError.emptyName
        }

        self.id = id
        self.name = name
        self.kind = kind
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
    public var receivedDate: Date
    public var recurrence: RecurrenceRule?
    public var categoryID: BudgetCategory.ID?

    public init(
        id: UUID = UUID(),
        name: String,
        amount: Money,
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
        self.receivedDate = receivedDate
        self.recurrence = recurrence
        self.categoryID = categoryID
    }
}

public struct Bill: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var amount: Money
    public var dueDate: Date
    public var paymentState: PaymentState
    public var recurrence: RecurrenceRule?
    public var categoryID: BudgetCategory.ID?

    public init(
        id: UUID = UUID(),
        name: String,
        amount: Money,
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
        self.dueDate = dueDate
        self.paymentState = paymentState
        self.recurrence = recurrence
        self.categoryID = categoryID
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
