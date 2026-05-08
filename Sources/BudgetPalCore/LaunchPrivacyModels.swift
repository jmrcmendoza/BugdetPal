import Foundation

public enum LaunchPrivacyValidationError: Error, Equatable {
    case disallowedField(String)
    case sensitiveLabel(String)
}

public enum LaunchSignalKind: String, Codable, Equatable, Sendable {
    case analyticsEvent
    case crashBreadcrumb
    case crashCustomKey
    case supportDiagnostic
}

public enum LaunchSignalName: String, Codable, Equatable, Sendable {
    case appLaunched
    case onboardingStarted
    case onboardingCompleted
    case recordCreated
    case recordUpdated
    case billPaidStateChanged
    case safeToSpendViewed
    case supportOpened
    case gmailConnectStarted
    case gmailDisconnectCompleted
    case proposalReviewAction
    case appErrorShown
}

public enum LaunchSignalField: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case workflow
    case screen
    case recordType
    case action
    case status
    case errorClass
    case provider
    case enabled
    case countBucket
    case durationBucket
}

public struct LaunchPrivacySafeLabel: Codable, Equatable, Hashable, Sendable {
    public var rawValue: String

    public init(_ rawValue: String) throws {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isSafe(trimmed) else {
            throw LaunchPrivacyValidationError.sensitiveLabel(rawValue)
        }

        self.rawValue = trimmed
    }

    public static func isSafe(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 64 else {
            return false
        }
        guard trimmed.range(of: #"^[a-z0-9_]+$"#, options: .regularExpression) != nil else {
            return false
        }

        let lowercased = trimmed.lowercased()
        let blockedTerms = [
            "amount",
            "balance",
            "safe_to_spend_value",
            "bill_name",
            "merchant",
            "payee",
            "email_subject",
            "email_body",
            "email_snippet",
            "raw_email",
            "parser_payload",
            "parser_evidence",
            "ai_prompt",
            "ai_response",
            "oauth_token",
            "access_token",
            "refresh_token",
            "support_message",
            "account_number"
        ]
        guard !blockedTerms.contains(where: { lowercased.contains($0) }) else {
            return false
        }

        let sensitivePatterns = [
            #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
            #"(tok|token|secret|bearer|password|authorization)"#,
            #"[0-9]{4,}"#
        ]

        return !sensitivePatterns.contains { pattern in
            trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }
}

public enum LaunchSignalValue: Codable, Equatable, Sendable {
    case label(LaunchPrivacySafeLabel)
    case flag(Bool)
    case countBucket(CountBucket)
    case durationBucket(DurationBucket)

    public enum CountBucket: String, Codable, Equatable, Sendable {
        case zero
        case one
        case twoToFive
        case sixToTen
        case moreThanTen
    }

    public enum DurationBucket: String, Codable, Equatable, Sendable {
        case underOneSecond
        case oneToThreeSeconds
        case threeToTenSeconds
        case moreThanTenSeconds
    }
}

public struct LaunchSignal: Codable, Equatable, Sendable {
    public var kind: LaunchSignalKind
    public var name: LaunchSignalName
    public var fields: [LaunchSignalField: LaunchSignalValue]

    public init(
        kind: LaunchSignalKind,
        name: LaunchSignalName,
        fields: [LaunchSignalField: LaunchSignalValue] = [:]
    ) throws {
        try Self.validate(fields: fields)

        self.kind = kind
        self.name = name
        self.fields = fields
    }

    private static func validate(fields: [LaunchSignalField: LaunchSignalValue]) throws {
        for (field, value) in fields {
            switch (field, value) {
            case (.workflow, .label),
                 (.screen, .label),
                 (.recordType, .label),
                 (.action, .label),
                 (.status, .label),
                 (.errorClass, .label),
                 (.provider, .label):
                continue
            case (.enabled, .flag):
                continue
            case (.countBucket, .countBucket):
                continue
            case (.durationBucket, .durationBucket):
                continue
            default:
                throw LaunchPrivacyValidationError.disallowedField(field.rawValue)
            }
        }
    }
}

public enum LaunchPrivacyReview {
    public static let disallowedPayloadExamples = [
        "raw financial amounts",
        "balances",
        "bill names",
        "merchant or payee names",
        "user-entered notes",
        "raw email sender, subject, snippet, or body",
        "OAuth tokens",
        "parser payloads or evidence",
        "AI prompts or responses",
        "support message text"
    ]

    public static func accepts(_ signal: LaunchSignal) -> Bool {
        signal.fields.values.allSatisfy { value in
            if case let .label(label) = value {
                return LaunchPrivacySafeLabel.isSafe(label.rawValue)
            }
            return true
        }
    }
}
