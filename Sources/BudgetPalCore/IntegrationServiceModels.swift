import Foundation

public protocol TokenStore {
    func saveToken(_ token: SecureToken, for key: String) throws
    func loadToken(for key: String) throws -> SecureToken?
    func deleteToken(for key: String) throws
}

public struct SecureToken: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date?

    public init(accessToken: String, refreshToken: String? = nil, expiresAt: Date? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }
}

public struct GmailOAuthConfiguration: Codable, Equatable, Sendable {
    public var clientID: String
    public var redirectURI: String
    public var scopes: [GmailOAuthScope]

    public init(
        clientID: String,
        redirectURI: String,
        scopes: [GmailOAuthScope] = GmailConsentPolicy().requiredScopes
    ) {
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.scopes = scopes
    }
}

@MainActor
public protocol GmailOAuthManaging {
    func connectionState() async -> OAuthConnectionState
    func connect(configuration: GmailOAuthConfiguration) async throws -> OAuthConnectionState
    func disconnect() async throws -> OAuthConnectionState
}

public struct GmailMessageEnvelope: Equatable, Sendable {
    public var candidate: FinanceEmailCandidate
    public var content: EmailMessageContent

    public init(candidate: FinanceEmailCandidate, content: EmailMessageContent) {
        self.candidate = candidate
        self.content = content
    }
}

@MainActor
public protocol GmailClient {
    func fetchMessages(boundary: EmailSyncBoundary) async throws -> [GmailMessageEnvelope]
}

public enum FinanceEmailClassification: Codable, Equatable, Sendable {
    case included(reasons: [String])
    case ignored(reasons: [String])
}

public protocol EmailDiscoveryService {
    func classify(_ candidate: FinanceEmailCandidate) -> FinanceEmailClassification
}

@MainActor
public protocol EmailSyncService {
    func scan(boundary: EmailSyncBoundary) async throws -> [ProposedFinancialRecord]
}

public struct AIEmailParsingSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var userConsentedAt: Date?
    public var retentionDays: Int
    public var endpointURL: URL?

    public init(
        isEnabled: Bool = false,
        userConsentedAt: Date? = nil,
        retentionDays: Int = 0,
        endpointURL: URL? = nil
    ) {
        self.isEnabled = isEnabled
        self.userConsentedAt = userConsentedAt
        self.retentionDays = max(0, retentionDays)
        self.endpointURL = endpointURL
    }
}

public struct AIEmailParsingRequest: Codable, Equatable, Sendable {
    public var source: EmailMessageSourceReference
    public var senderDomain: String?
    public var subjectExcerpt: String?
    public var snippetExcerpt: String?
    public var bodyExcerpt: String
    public var deterministicKindHint: ProposedRecordKind?
    public var createdAt: Date

    public init(
        source: EmailMessageSourceReference,
        senderDomain: String?,
        subjectExcerpt: String?,
        snippetExcerpt: String?,
        bodyExcerpt: String,
        deterministicKindHint: ProposedRecordKind? = nil,
        createdAt: Date = Date()
    ) {
        self.source = source
        self.senderDomain = senderDomain
        self.subjectExcerpt = subjectExcerpt
        self.snippetExcerpt = snippetExcerpt
        self.bodyExcerpt = bodyExcerpt
        self.deterministicKindHint = deterministicKindHint
        self.createdAt = createdAt
    }
}

public struct AIEmailParsingResponse: Codable, Equatable, Sendable {
    public var kind: ProposedRecordKind
    public var amount: Money?
    public var occurredAt: Date?
    public var dueDate: Date?
    public var merchantOrPayee: String?
    public var categoryHint: String?
    public var paymentState: PaymentState?
    public var billAmountType: BillAmountType?
    public var billSpendingTreatment: BillSpendingTreatment?
    public var confidence: ParserConfidence
    public var evidenceReasons: [String]

    public init(
        kind: ProposedRecordKind,
        amount: Money? = nil,
        occurredAt: Date? = nil,
        dueDate: Date? = nil,
        merchantOrPayee: String? = nil,
        categoryHint: String? = nil,
        paymentState: PaymentState? = nil,
        billAmountType: BillAmountType? = nil,
        billSpendingTreatment: BillSpendingTreatment? = nil,
        confidence: ParserConfidence,
        evidenceReasons: [String] = []
    ) {
        self.kind = kind
        self.amount = amount
        self.occurredAt = occurredAt
        self.dueDate = dueDate
        self.merchantOrPayee = merchantOrPayee
        self.categoryHint = categoryHint
        self.paymentState = paymentState
        self.billAmountType = billAmountType
        self.billSpendingTreatment = billSpendingTreatment
        self.confidence = confidence
        self.evidenceReasons = evidenceReasons
    }

    public func proposedRecord(
        source: EmailMessageSourceReference,
        parserIdentifier: String = "openai-assisted-email-parser-v1",
        createdAt: Date = Date()
    ) throws -> ProposedFinancialRecord {
        try ProposedFinancialRecord(
            kind: kind,
            source: source,
            parserIdentifier: parserIdentifier,
            amount: amount,
            occurredAt: occurredAt,
            dueDate: dueDate,
            merchantOrPayee: Self.cleanMerchantOrPayee(merchantOrPayee),
            categoryHint: categoryHint,
            paymentState: paymentState,
            billAmountType: billAmountType,
            billSpendingTreatment: billSpendingTreatment,
            confidence: confidence,
            createdAt: createdAt
        )
    }

    private static func cleanMerchantOrPayee(_ value: String?) -> String? {
        guard let value else { return nil }
        let withoutAddress = value.split(separator: "<", maxSplits: 1).first.map(String.init) ?? value
        let cleaned = withoutAddress
            .replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}

@MainActor
public protocol AIEmailParsingClient {
    func parse(_ request: AIEmailParsingRequest) async throws -> AIEmailParsingResponse
}

public struct OpenAIEmailParsingConfiguration: Codable, Equatable, Sendable {
    public var defaultModel: String
    public var fallbackModel: String
    public var endpointPath: String

    public init(
        defaultModel: String = "gpt-5.4-mini",
        fallbackModel: String = "gpt-5.4",
        endpointPath: String = "/parse-email"
    ) {
        self.defaultModel = defaultModel
        self.fallbackModel = fallbackModel
        self.endpointPath = endpointPath
    }
}

public protocol CloudSyncService {
    func status() async -> CloudSyncStatusSummary
    func syncTrustedRecords() async throws -> CloudSyncStatusSummary
    func deleteUserData(scopes: [UserDataDeletionScope]) async throws -> UserDataDeletionPlan
    func exportUserData(requestID: String) async throws -> UserDataExportManifest
}

public struct FirebaseLaunchSignalSink: Codable, Equatable, Sendable {
    public var analyticsEnabled: Bool
    public var crashReportingEnabled: Bool

    public init(analyticsEnabled: Bool = false, crashReportingEnabled: Bool = false) {
        self.analyticsEnabled = analyticsEnabled
        self.crashReportingEnabled = crashReportingEnabled
    }
}
