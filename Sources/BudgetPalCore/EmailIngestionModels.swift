import Foundation

public enum EmailIngestionValidationError: Error, Equatable {
    case emptyAccountIdentifierHash
    case emptyMessageID
    case emptyParserIdentifier
    case invalidConfidence
    case invalidSyncBoundary
    case emptyDuplicateFingerprint
    case invalidMerchantWatchlistEntry
}

public enum EmailProviderKind: String, Codable, Equatable, Sendable {
    case gmail
}

public enum GmailOAuthScope: String, Codable, Equatable, Sendable {
    case profile = "profile"
    case email = "email"
    case gmailReadonly = "https://www.googleapis.com/auth/gmail.readonly"
}

public struct GmailConsentPolicy: Codable, Equatable, Sendable {
    public var requiredScopes: [GmailOAuthScope]
    public var inAppExplanation: String
    public var disconnectExplanation: String

    public init(
        requiredScopes: [GmailOAuthScope] = [.profile, .email, .gmailReadonly],
        inAppExplanation: String = "BudgetPal scans only the Gmail messages inside the boundaries you choose and creates proposed budget records for your review.",
        disconnectExplanation: String = "Disconnecting Gmail stops future scans and removes stored token state. Existing confirmed budget records remain because they were approved by you."
    ) {
        self.requiredScopes = requiredScopes
        self.inAppExplanation = inAppExplanation
        self.disconnectExplanation = disconnectExplanation
    }
}

public enum OAuthConnectionState: Codable, Equatable, Sendable {
    case disconnected
    case connecting
    case connected(provider: EmailProviderKind, accountIdentifierHash: String, connectedAt: Date)
    case failed(OAuthConnectionFailure)
}

public enum OAuthConnectionFailure: String, Codable, Error, Equatable, Sendable {
    case userDeniedPermission
    case expiredToken
    case revokedAccess
    case missingRequiredScope
    case providerUnavailable
    case unknown
}

public struct EmailSyncBoundary: Codable, Equatable, Sendable {
    public var startDate: Date
    public var endDate: Date
    public var includedLabelIDs: [String]
    public var excludedLabelIDs: [String]
    public var providerQuery: String?
    public var maxMessages: Int

    public init(
        startDate: Date,
        endDate: Date,
        includedLabelIDs: [String] = [],
        excludedLabelIDs: [String] = [],
        providerQuery: String? = nil,
        maxMessages: Int = 500
    ) throws {
        guard startDate < endDate, maxMessages > 0 else {
            throw EmailIngestionValidationError.invalidSyncBoundary
        }

        self.startDate = startDate
        self.endDate = endDate
        self.includedLabelIDs = includedLabelIDs
        self.excludedLabelIDs = excludedLabelIDs
        self.providerQuery = providerQuery
        self.maxMessages = maxMessages
    }
}

public enum EmailSyncFailure: String, CaseIterable, Codable, Equatable, Sendable {
    case notConnected
    case permissionDenied
    case expiredToken
    case quotaExceeded
    case networkUnavailable
    case noCandidatesFound
    case parserFailed
    case retryableProviderError
}

public struct EmailMessageSourceReference: Codable, Equatable, Sendable {
    public var provider: EmailProviderKind
    public var accountIdentifierHash: String
    public var messageID: String
    public var threadID: String?
    public var historyID: String?
    public var internalDate: Date
    public var senderDomain: String?
    public var subjectHash: String?

    public init(
        provider: EmailProviderKind,
        accountIdentifierHash: String,
        messageID: String,
        threadID: String? = nil,
        historyID: String? = nil,
        internalDate: Date,
        senderDomain: String? = nil,
        subjectHash: String? = nil
    ) throws {
        guard !accountIdentifierHash.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EmailIngestionValidationError.emptyAccountIdentifierHash
        }
        guard !messageID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EmailIngestionValidationError.emptyMessageID
        }

        self.provider = provider
        self.accountIdentifierHash = accountIdentifierHash
        self.messageID = messageID
        self.threadID = threadID
        self.historyID = historyID
        self.internalDate = internalDate
        self.senderDomain = senderDomain
        self.subjectHash = subjectHash
    }

    public var stableMessageFingerprint: String {
        [
            provider.rawValue,
            accountIdentifierHash,
            messageID
        ].joined(separator: ":")
    }
}

public struct FinanceEmailCandidate: Equatable, Sendable {
    public var source: EmailMessageSourceReference
    public var sender: String
    public var subject: String
    public var receivedAt: Date
    public var snippet: String?
    public var discoveryReasons: [String]

    public init(
        source: EmailMessageSourceReference,
        sender: String,
        subject: String,
        receivedAt: Date,
        snippet: String? = nil,
        discoveryReasons: [String] = []
    ) {
        self.source = source
        self.sender = sender
        self.subject = subject
        self.receivedAt = receivedAt
        self.snippet = snippet
        self.discoveryReasons = discoveryReasons
    }
}

public enum ProposedRecordKind: String, Codable, Equatable, Sendable {
    case income
    case bill
    case expense
    case payment
    case refund
}

public enum ProposedRecordReviewState: Codable, Equatable, Sendable {
    case pending
    case confirmed(on: Date)
    case rejected(on: Date)
    case deferred(until: Date?)
    case merged(into: UUID, on: Date)
}

public struct ParserConfidence: Codable, Equatable, Sendable {
    public var score: Decimal
    public var reasons: [String]

    public init(score: Decimal, reasons: [String] = []) throws {
        guard score >= 0, score <= 1 else {
            throw EmailIngestionValidationError.invalidConfidence
        }

        self.score = score
        self.reasons = reasons
    }
}

public struct ProposedFinancialRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var kind: ProposedRecordKind
    public var source: EmailMessageSourceReference
    public var parserIdentifier: String
    public var amount: Money?
    public var occurredAt: Date?
    public var dueDate: Date?
    public var merchantOrPayee: String?
    public var categoryHint: String?
    public var paymentState: PaymentState?
    public var billAmountType: BillAmountType?
    public var billSpendingTreatment: BillSpendingTreatment?
    public var transactionReference: String?
    public var confidence: ParserConfidence
    public var reviewState: ProposedRecordReviewState
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        kind: ProposedRecordKind,
        source: EmailMessageSourceReference,
        parserIdentifier: String,
        amount: Money? = nil,
        occurredAt: Date? = nil,
        dueDate: Date? = nil,
        merchantOrPayee: String? = nil,
        categoryHint: String? = nil,
        paymentState: PaymentState? = nil,
        billAmountType: BillAmountType? = nil,
        billSpendingTreatment: BillSpendingTreatment? = nil,
        transactionReference: String? = nil,
        confidence: ParserConfidence,
        reviewState: ProposedRecordReviewState = .pending,
        createdAt: Date = Date()
    ) throws {
        guard !parserIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EmailIngestionValidationError.emptyParserIdentifier
        }

        self.id = id
        self.kind = kind
        self.source = source
        self.parserIdentifier = parserIdentifier
        self.amount = amount
        self.occurredAt = occurredAt
        self.dueDate = dueDate
        self.merchantOrPayee = merchantOrPayee
        self.categoryHint = categoryHint
        self.paymentState = paymentState
        self.billAmountType = billAmountType
        self.billSpendingTreatment = billSpendingTreatment
        self.transactionReference = Self.cleanTransactionReference(transactionReference)
        self.confidence = confidence
        self.reviewState = reviewState
        self.createdAt = createdAt
    }

    public var isTrustedFinancialState: Bool {
        false
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case source
        case parserIdentifier
        case amount
        case occurredAt
        case dueDate
        case merchantOrPayee
        case categoryHint
        case paymentState
        case billAmountType
        case billSpendingTreatment
        case transactionReference
        case confidence
        case reviewState
        case createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.kind = try container.decode(ProposedRecordKind.self, forKey: .kind)
        self.source = try container.decode(EmailMessageSourceReference.self, forKey: .source)
        self.parserIdentifier = try container.decode(String.self, forKey: .parserIdentifier)
        self.amount = try container.decodeIfPresent(Money.self, forKey: .amount)
        self.occurredAt = try container.decodeIfPresent(Date.self, forKey: .occurredAt)
        self.dueDate = try container.decodeIfPresent(Date.self, forKey: .dueDate)
        self.merchantOrPayee = try container.decodeIfPresent(String.self, forKey: .merchantOrPayee)
        self.categoryHint = try container.decodeIfPresent(String.self, forKey: .categoryHint)
        self.paymentState = try container.decodeIfPresent(PaymentState.self, forKey: .paymentState)
        self.billAmountType = try container.decodeIfPresent(BillAmountType.self, forKey: .billAmountType)
        self.billSpendingTreatment = try container.decodeIfPresent(
            BillSpendingTreatment.self,
            forKey: .billSpendingTreatment
        )
        self.transactionReference = Self.cleanTransactionReference(try container.decodeIfPresent(
            String.self,
            forKey: .transactionReference
        ))
        self.confidence = try container.decode(ParserConfidence.self, forKey: .confidence)
        self.reviewState = try container.decode(ProposedRecordReviewState.self, forKey: .reviewState)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    private static func cleanTransactionReference(_ value: String?) -> String? {
        guard let value else { return nil }
        let cleaned = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return cleaned.isEmpty ? nil : String(cleaned.prefix(80))
    }
}

public struct MerchantWatchlistEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var senderDomain: String
    public var displayName: String
    public var defaultCategoryID: UUID
    public var allowedRecordKinds: [ProposedRecordKind]
    public var isEnabled: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        senderDomain: String,
        displayName: String? = nil,
        defaultCategoryID: UUID,
        allowedRecordKinds: [ProposedRecordKind] = [.expense, .bill],
        isEnabled: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) throws {
        let normalizedDomain = try Self.normalizedDomain(senderDomain)
        guard allowedRecordKinds.contains(.expense) || allowedRecordKinds.contains(.bill) else {
            throw EmailIngestionValidationError.invalidMerchantWatchlistEntry
        }

        self.id = id
        self.senderDomain = normalizedDomain
        self.displayName = Self.normalizedDisplayName(displayName, fallbackDomain: normalizedDomain)
        self.defaultCategoryID = defaultCategoryID
        var normalizedKinds: [ProposedRecordKind] = []
        for kind in allowedRecordKinds where kind == .expense || kind == .bill {
            if !normalizedKinds.contains(kind) {
                normalizedKinds.append(kind)
            }
        }
        self.allowedRecordKinds = normalizedKinds.sorted { $0.rawValue < $1.rawValue }
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public static func normalizedDomain(_ value: String) throws -> String {
        var trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.hasPrefix("http://") {
            trimmed.removeFirst("http://".count)
        } else if trimmed.hasPrefix("https://") {
            trimmed.removeFirst("https://".count)
        }
        trimmed = trimmed
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            .replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
        guard !trimmed.contains("@"),
              trimmed.contains("."),
              trimmed.range(of: #"^[a-z0-9.-]+\.[a-z]{2,}$"#, options: .regularExpression) != nil else {
            throw EmailIngestionValidationError.invalidMerchantWatchlistEntry
        }
        try ParserPatternMatch.validateSanitized(trimmed)
        return trimmed
    }

    private static func normalizedDisplayName(_ value: String?, fallbackDomain: String) -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? fallbackDomain : String(trimmed.prefix(80))
    }
}

public struct ProposedRecordDuplicateKey: Codable, Equatable, Hashable, Sendable {
    public var sourceFingerprint: String
    public var financialFingerprint: String

    public init(sourceFingerprint: String, financialFingerprint: String) throws {
        guard !sourceFingerprint.isEmpty, !financialFingerprint.isEmpty else {
            throw EmailIngestionValidationError.emptyDuplicateFingerprint
        }

        self.sourceFingerprint = sourceFingerprint
        self.financialFingerprint = financialFingerprint
    }

    public init(proposal: ProposedFinancialRecord) throws {
        let amountFingerprint = proposal.amount.map { "\($0.currencyCode):\($0.amount)" } ?? "amount:unknown"
        let dateFingerprint = proposal.occurredAt ?? proposal.dueDate ?? proposal.source.internalDate
        let payeeFingerprint = proposal.merchantOrPayee?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? "payee:unknown"
        let financialFingerprint = [
            proposal.kind.rawValue,
            amountFingerprint,
            ISO8601DateFormatter().string(from: dateFingerprint),
            payeeFingerprint
        ].joined(separator: ":")

        try self.init(
            sourceFingerprint: proposal.source.stableMessageFingerprint,
            financialFingerprint: financialFingerprint
        )
    }
}

public enum ProposedRecordDuplicateDetector {
    public static func containsDuplicate(
        of proposal: ProposedFinancialRecord,
        in existingProposals: [ProposedFinancialRecord],
        confirmedSourceFingerprints: Set<String> = []
    ) throws -> Bool {
        let proposalKey = try ProposedRecordDuplicateKey(proposal: proposal)
        if confirmedSourceFingerprints.contains(proposalKey.sourceFingerprint) {
            return true
        }

        for existingProposal in existingProposals {
            let existingKey = try ProposedRecordDuplicateKey(proposal: existingProposal)
            if existingKey.sourceFingerprint == proposalKey.sourceFingerprint ||
                existingKey.financialFingerprint == proposalKey.financialFingerprint {
                return true
            }
        }

        return false
    }
}

public enum EmailIngestionPrivacy {
    public static func redactedDebugSummary(for candidate: FinanceEmailCandidate) -> String {
        [
            "provider=\(candidate.source.provider.rawValue)",
            "messageFingerprint=\(candidate.source.stableMessageFingerprint)",
            "senderDomain=\(candidate.source.senderDomain ?? "unknown")",
            "receivedAt=\(ISO8601DateFormatter().string(from: candidate.receivedAt))",
            "reasons=\(candidate.discoveryReasons.joined(separator: ","))"
        ].joined(separator: " ")
    }
}
