import Foundation

public enum BudgetCadence: Codable, Equatable, Sendable {
    case monthly
    case payCycle(days: Int)

    public var label: String {
        switch self {
        case .monthly:
            return "Monthly"
        case let .payCycle(days):
            return "Every \(days) days"
        }
    }
}

public enum UserPreferenceValidationError: Error, Equatable {
    case emptyCurrencyCode
    case unsupportedCurrencyCode
    case invalidPayCycle
    case invalidReminderOffset
    case invalidReminderTime
    case emptyAccountPassword
    case accountAlreadyExists
    case accountNotConfigured
    case invalidPassword
    case locked
}

public struct BudgetPreferences: Codable, Equatable, Sendable {
    public var cadence: BudgetCadence
    public var currencyCode: String
    public var remindersEnabled: Bool
    public var aiParsingEnabled: Bool
    public var cloudSyncEnabled: Bool
    public var gmailSyncEnabled: Bool

    private enum CodingKeys: String, CodingKey {
        case cadence
        case currencyCode
        case remindersEnabled
        case aiParsingEnabled
        case cloudSyncEnabled
        case gmailSyncEnabled
    }

    public init(
        cadence: BudgetCadence = .monthly,
        currencyCode: String = SupportedCurrency.defaultHomeCurrency.rawValue,
        remindersEnabled: Bool = false,
        aiParsingEnabled: Bool = false,
        cloudSyncEnabled: Bool = false,
        gmailSyncEnabled: Bool = false
    ) throws {
        guard !currencyCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw UserPreferenceValidationError.emptyCurrencyCode
        }
        guard SupportedCurrency(rawValue: currencyCode.uppercased()) != nil else {
            throw UserPreferenceValidationError.unsupportedCurrencyCode
        }
        if case let .payCycle(days) = cadence, days < 1 {
            throw UserPreferenceValidationError.invalidPayCycle
        }

        self.cadence = cadence
        self.currencyCode = currencyCode.uppercased()
        self.remindersEnabled = remindersEnabled
        self.aiParsingEnabled = aiParsingEnabled
        self.cloudSyncEnabled = cloudSyncEnabled
        self.gmailSyncEnabled = gmailSyncEnabled
    }

    public static var `default`: BudgetPreferences {
        try! BudgetPreferences()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            cadence: container.decodeIfPresent(BudgetCadence.self, forKey: .cadence) ?? .monthly,
            currencyCode: container.decodeIfPresent(String.self, forKey: .currencyCode) ?? SupportedCurrency.defaultHomeCurrency.rawValue,
            remindersEnabled: container.decodeIfPresent(Bool.self, forKey: .remindersEnabled) ?? false,
            aiParsingEnabled: container.decodeIfPresent(Bool.self, forKey: .aiParsingEnabled) ?? false,
            cloudSyncEnabled: container.decodeIfPresent(Bool.self, forKey: .cloudSyncEnabled) ?? false,
            gmailSyncEnabled: container.decodeIfPresent(Bool.self, forKey: .gmailSyncEnabled) ?? false
        )
    }
}

public struct OnboardingState: Codable, Equatable, Sendable {
    public var completedAt: Date?
    public var acceptedLocalFirstPrivacy: Bool
    public var notificationPermissionPrompted: Bool

    public init(
        completedAt: Date? = nil,
        acceptedLocalFirstPrivacy: Bool = false,
        notificationPermissionPrompted: Bool = false
    ) {
        self.completedAt = completedAt
        self.acceptedLocalFirstPrivacy = acceptedLocalFirstPrivacy
        self.notificationPermissionPrompted = notificationPermissionPrompted
    }

    public var isComplete: Bool {
        completedAt != nil && acceptedLocalFirstPrivacy
    }
}

public struct LocalAccountState: Codable, Equatable, Sendable {
    public var createdAt: Date?
    public var homeCurrencyCode: String
    public var sessionExpiresAt: Date?

    public init(
        createdAt: Date? = nil,
        homeCurrencyCode: String = SupportedCurrency.defaultHomeCurrency.rawValue,
        sessionExpiresAt: Date? = nil
    ) {
        self.createdAt = createdAt
        self.homeCurrencyCode = SupportedCurrency(rawValue: homeCurrencyCode.uppercased())?.rawValue
            ?? SupportedCurrency.defaultHomeCurrency.rawValue
        self.sessionExpiresAt = sessionExpiresAt
    }

    public var isConfigured: Bool {
        createdAt != nil
    }

    public func isUnlocked(now: Date = Date()) -> Bool {
        guard let sessionExpiresAt else { return false }
        return sessionExpiresAt > now
    }
}

public struct BillPaymentOverride: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var billID: UUID
    public var occurrenceDate: Date
    public var paymentState: PaymentState
    public var updatedAt: Date

    public init(
        billID: UUID,
        occurrenceDate: Date,
        paymentState: PaymentState,
        updatedAt: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) {
        self.billID = billID
        self.occurrenceDate = occurrenceDate
        self.paymentState = paymentState
        self.updatedAt = updatedAt
        self.id = Self.key(billID: billID, occurrenceDate: occurrenceDate, calendar: calendar)
    }

    public static func key(
        billID: UUID,
        occurrenceDate: Date,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: occurrenceDate)
        let year = components.year ?? 0
        let month = components.month ?? 0
        let day = components.day ?? 0
        return "\(billID.uuidString):\(String(format: "%04d-%02d-%02d", year, month, day))"
    }
}

public struct ReminderPreference: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var billID: UUID
    public var isEnabled: Bool
    public var daysBeforeDue: Int
    public var hour: Int
    public var minute: Int

    public init(
        id: UUID = UUID(),
        billID: UUID,
        isEnabled: Bool = true,
        daysBeforeDue: Int = 1,
        hour: Int = 9,
        minute: Int = 0
    ) throws {
        guard daysBeforeDue >= 0 else {
            throw UserPreferenceValidationError.invalidReminderOffset
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else {
            throw UserPreferenceValidationError.invalidReminderTime
        }

        self.id = id
        self.billID = billID
        self.isEnabled = isEnabled
        self.daysBeforeDue = daysBeforeDue
        self.hour = hour
        self.minute = minute
    }
}

public struct ReminderSuggestionDecision: Codable, Equatable, Identifiable, Sendable {
    public enum State: String, Codable, Equatable, Sendable {
        case pending
        case approved
        case dismissed
    }

    public var id: UUID
    public var insightID: UUID
    public var billID: UUID?
    public var state: State
    public var decidedAt: Date?

    public init(
        id: UUID = UUID(),
        insightID: UUID,
        billID: UUID? = nil,
        state: State = .pending,
        decidedAt: Date? = nil
    ) {
        self.id = id
        self.insightID = insightID
        self.billID = billID
        self.state = state
        self.decidedAt = decidedAt
    }
}
