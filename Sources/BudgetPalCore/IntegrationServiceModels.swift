import Foundation

public protocol TokenStore {
    func saveToken(_ token: SecureToken, for key: String) throws
    func loadToken(for key: String) throws -> SecureToken?
    func deleteToken(for key: String) throws
}

public struct ProfileAuthSession: Codable, Equatable, Sendable {
    public var profileID: String
    public var email: String
    public var accessToken: String
    public var refreshToken: String
    public var expiresAt: Date?
    public var signedInAt: Date

    public init(
        profileID: String,
        email: String,
        accessToken: String,
        refreshToken: String,
        expiresAt: Date? = nil,
        signedInAt: Date = Date()
    ) {
        self.profileID = profileID
        self.email = email
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.signedInAt = signedInAt
    }

    public var isExpired: Bool {
        guard let expiresAt else { return false }
        return expiresAt <= Date()
    }
}

public struct ProfileSyncRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var recordKind: SyncableRecordKind
    public var trustedRecordID: String
    public var updatedAt: Date
    public var deletedAt: Date?
    public var deviceID: String
    public var schemaVersion: Int
    public var payloadData: Data?

    public init(
        id: String,
        recordKind: SyncableRecordKind,
        trustedRecordID: String,
        updatedAt: Date,
        deletedAt: Date? = nil,
        deviceID: String,
        schemaVersion: Int = 1,
        payloadData: Data?
    ) throws {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CloudSyncValidationError.emptyRecordIdentifier
        }
        guard !deviceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CloudSyncValidationError.emptyDeviceIdentifier
        }
        self.id = id
        self.recordKind = recordKind
        self.trustedRecordID = trustedRecordID
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
        self.deviceID = deviceID
        self.schemaVersion = schemaVersion
        self.payloadData = payloadData
    }

    public var isDeleted: Bool {
        deletedAt != nil
    }
}

public struct ProfileSyncChanges: Codable, Equatable, Sendable {
    public var records: [ProfileSyncRecord]
    public var serverCursor: Date?

    public init(records: [ProfileSyncRecord], serverCursor: Date? = nil) {
        self.records = records
        self.serverCursor = serverCursor
    }
}

@MainActor
public protocol ProfileSyncService {
    func signUp(email: String, password: String) async throws -> ProfileAuthSession
    func signIn(email: String, password: String) async throws -> ProfileAuthSession
    func refreshSession(_ session: ProfileAuthSession) async throws -> ProfileAuthSession
    func signOut(_ session: ProfileAuthSession?) async throws
    func deleteAccount(session: ProfileAuthSession) async throws
    func pullChanges(session: ProfileAuthSession, since cursor: Date?) async throws -> ProfileSyncChanges
    func push(records: [ProfileSyncRecord], session: ProfileAuthSession) async throws -> ProfileSyncChanges
    func exportUserData(session: ProfileAuthSession) async throws -> UserDataExportManifest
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

    public var needsRefresh: Bool {
        guard let expiresAt else { return false }
        return expiresAt <= Date().addingTimeInterval(60)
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

public struct AIBetaIdentity: Codable, Equatable, Sendable {
    public var appleUserID: String
    public var identityToken: String
    public var email: String?
    public var signedInAt: Date

    public init(appleUserID: String, identityToken: String, email: String? = nil, signedInAt: Date = Date()) {
        self.appleUserID = appleUserID
        self.identityToken = identityToken
        self.email = email
        self.signedInAt = signedInAt
    }
}

public struct AIBetaFeatureFlags: Codable, Equatable, Sendable {
    public var aiBetaEnabled: Bool
    public var aiParsingEnabled: Bool
    public var aiAssistEnabled: Bool
    public var reason: String?

    public init(
        aiBetaEnabled: Bool = false,
        aiParsingEnabled: Bool = false,
        aiAssistEnabled: Bool = false,
        reason: String? = nil
    ) {
        self.aiBetaEnabled = aiBetaEnabled
        self.aiParsingEnabled = aiParsingEnabled
        self.aiAssistEnabled = aiAssistEnabled
        self.reason = reason
    }
}

public enum AIBetaSignInStatus: String, Codable, Equatable, Sendable {
    case idle
    case requesting
    case succeeded
    case failed
    case cancelled
}

public struct AIBetaSignInState: Codable, Equatable, Sendable {
    public var status: AIBetaSignInStatus
    public var lastAttemptAt: Date?
    public var lastCompletedAt: Date?
    public var appleUserID: String?
    public var emailWasReturned: Bool
    public var identityTokenWasReturned: Bool
    public var errorDomain: String?
    public var errorCode: Int?
    public var message: String?

    public init(
        status: AIBetaSignInStatus = .idle,
        lastAttemptAt: Date? = nil,
        lastCompletedAt: Date? = nil,
        appleUserID: String? = nil,
        emailWasReturned: Bool = false,
        identityTokenWasReturned: Bool = false,
        errorDomain: String? = nil,
        errorCode: Int? = nil,
        message: String? = nil
    ) {
        self.status = status
        self.lastAttemptAt = lastAttemptAt
        self.lastCompletedAt = lastCompletedAt
        self.appleUserID = appleUserID
        self.emailWasReturned = emailWasReturned
        self.identityTokenWasReturned = identityTokenWasReturned
        self.errorDomain = errorDomain
        self.errorCode = errorCode
        self.message = message
    }
}

public struct AIBetaAccessState: Codable, Equatable, Sendable {
    public var identity: AIBetaIdentity?
    public var flags: AIBetaFeatureFlags
    public var lastCheckedAt: Date?
    public var signInState: AIBetaSignInState

    public init(
        identity: AIBetaIdentity? = nil,
        flags: AIBetaFeatureFlags = AIBetaFeatureFlags(),
        lastCheckedAt: Date? = nil,
        signInState: AIBetaSignInState = AIBetaSignInState()
    ) {
        self.identity = identity
        self.flags = flags
        self.lastCheckedAt = lastCheckedAt
        self.signInState = signInState
    }

    private enum CodingKeys: String, CodingKey {
        case identity
        case flags
        case lastCheckedAt
        case signInState
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.identity = try container.decodeIfPresent(AIBetaIdentity.self, forKey: .identity)
        self.flags = try container.decodeIfPresent(AIBetaFeatureFlags.self, forKey: .flags) ?? AIBetaFeatureFlags()
        self.lastCheckedAt = try container.decodeIfPresent(Date.self, forKey: .lastCheckedAt)
        self.signInState = try container.decodeIfPresent(AIBetaSignInState.self, forKey: .signInState) ?? AIBetaSignInState()
    }
}

public struct AIBetaFeatureFlagRequest: Codable, Equatable, Sendable {
    public var identityToken: String?
    public var profileAccessToken: String?

    public init(identityToken: String?, profileAccessToken: String? = nil) {
        self.identityToken = identityToken
        self.profileAccessToken = profileAccessToken
    }
}

public enum AIAssistanceTask: String, Codable, Equatable, Sendable {
    case recordDraft
    case categorySuggestion
    case recurringSuggestion
    case insightSummary
}

public struct AIRecordDraftRequest: Codable, Equatable, Sendable {
    public var text: String
    public var preferredKind: ProposedRecordKind?
    public var currencyCode: String
    public var categoryNames: [String]
    public var createdAt: Date
    public var identityToken: String?
    public var profileAccessToken: String?

    public init(
        text: String,
        preferredKind: ProposedRecordKind? = nil,
        currencyCode: String,
        categoryNames: [String] = [],
        createdAt: Date = Date(),
        identityToken: String? = nil,
        profileAccessToken: String? = nil
    ) {
        self.text = text
        self.preferredKind = preferredKind
        self.currencyCode = currencyCode
        self.categoryNames = categoryNames
        self.createdAt = createdAt
        self.identityToken = identityToken
        self.profileAccessToken = profileAccessToken
    }
}

public struct AIRecordDraft: Codable, Equatable, Sendable {
    public var kind: ProposedRecordKind
    public var name: String?
    public var amount: Money?
    public var date: Date?
    public var categoryName: String?
    public var billAmountType: BillAmountType?
    public var billSpendingTreatment: BillSpendingTreatment?
    public var repeatsMonthly: Bool
    public var confidenceReasons: [String]

    public init(
        kind: ProposedRecordKind,
        name: String? = nil,
        amount: Money? = nil,
        date: Date? = nil,
        categoryName: String? = nil,
        billAmountType: BillAmountType? = nil,
        billSpendingTreatment: BillSpendingTreatment? = nil,
        repeatsMonthly: Bool = false,
        confidenceReasons: [String] = []
    ) {
        self.kind = kind
        self.name = name
        self.amount = amount
        self.date = date
        self.categoryName = categoryName
        self.billAmountType = billAmountType
        self.billSpendingTreatment = billSpendingTreatment
        self.repeatsMonthly = repeatsMonthly
        self.confidenceReasons = confidenceReasons
    }
}

public struct AICategorySuggestionRequest: Codable, Equatable, Sendable {
    public var expenseName: String
    public var amount: Money?
    public var categoryNames: [String]
    public var identityToken: String?
    public var profileAccessToken: String?

    public init(expenseName: String, amount: Money? = nil, categoryNames: [String], identityToken: String? = nil, profileAccessToken: String? = nil) {
        self.expenseName = expenseName
        self.amount = amount
        self.categoryNames = categoryNames
        self.identityToken = identityToken
        self.profileAccessToken = profileAccessToken
    }
}

public struct AICategorySuggestion: Codable, Equatable, Sendable {
    public var categoryName: String?
    public var confidence: Decimal
    public var reasons: [String]

    public init(categoryName: String?, confidence: Decimal, reasons: [String] = []) {
        self.categoryName = categoryName
        self.confidence = min(max(confidence, 0), 1)
        self.reasons = reasons
    }
}

public struct AITrustedRecordSummary: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var kind: ProposedRecordKind
    public var name: String
    public var amount: Money
    public var date: Date

    public init(id: UUID, kind: ProposedRecordKind, name: String, amount: Money, date: Date) {
        self.id = id
        self.kind = kind
        self.name = name
        self.amount = amount
        self.date = date
    }
}

public struct AIRecurringSuggestionRequest: Codable, Equatable, Sendable {
    public var records: [AITrustedRecordSummary]
    public var identityToken: String?
    public var profileAccessToken: String?

    public init(records: [AITrustedRecordSummary], identityToken: String? = nil, profileAccessToken: String? = nil) {
        self.records = records
        self.identityToken = identityToken
        self.profileAccessToken = profileAccessToken
    }
}

public struct AIRecurringSuggestion: Codable, Equatable, Sendable {
    public var sourceRecordIDs: [UUID]
    public var frequency: RecurrenceFrequency?
    public var summary: String

    public init(sourceRecordIDs: [UUID], frequency: RecurrenceFrequency?, summary: String) {
        self.sourceRecordIDs = sourceRecordIDs
        self.frequency = frequency
        self.summary = summary
    }
}

public struct AIInsightSummaryRequest: Codable, Equatable, Sendable {
    public var title: String
    public var summary: String
    public var explanation: String
    public var calculationInputs: [String]
    public var sourceRecordNames: [String]
    public var identityToken: String?
    public var profileAccessToken: String?

    public init(
        title: String,
        summary: String,
        explanation: String,
        calculationInputs: [String],
        sourceRecordNames: [String],
        identityToken: String? = nil,
        profileAccessToken: String? = nil
    ) {
        self.title = title
        self.summary = summary
        self.explanation = explanation
        self.calculationInputs = calculationInputs
        self.sourceRecordNames = sourceRecordNames
        self.identityToken = identityToken
        self.profileAccessToken = profileAccessToken
    }
}

public struct AIInsightSummary: Codable, Equatable, Sendable {
    public var text: String
    public var caveats: [String]

    public init(text: String, caveats: [String] = []) {
        self.text = text
        self.caveats = caveats
    }
}

public struct AIEmailParsingRequest: Codable, Equatable, Sendable {
    public struct BillContext: Codable, Equatable, Sendable {
        public var billID: UUID
        public var name: String
        public var currencyCode: String
        public var spendingTreatment: BillSpendingTreatment

        public init(
            billID: UUID,
            name: String,
            currencyCode: String,
            spendingTreatment: BillSpendingTreatment
        ) {
            self.billID = billID
            self.name = name
            self.currencyCode = currencyCode
            self.spendingTreatment = spendingTreatment
        }
    }

    public struct WatchedMerchantContext: Codable, Equatable, Sendable {
        public var displayName: String
        public var defaultCategoryName: String?
        public var allowedRecordKinds: [ProposedRecordKind]
        public var currencyCode: String
        public var categoryNames: [String]

        public init(
            displayName: String,
            defaultCategoryName: String?,
            allowedRecordKinds: [ProposedRecordKind] = [.expense, .bill],
            currencyCode: String,
            categoryNames: [String]
        ) {
            self.displayName = displayName
            self.defaultCategoryName = defaultCategoryName
            self.allowedRecordKinds = allowedRecordKinds
            self.currencyCode = currencyCode
            self.categoryNames = categoryNames
        }
    }

    public var source: EmailMessageSourceReference
    public var senderDomain: String?
    public var subjectExcerpt: String?
    public var snippetExcerpt: String?
    public var bodyExcerpt: String
    public var deterministicKindHint: ProposedRecordKind?
    public var matchedBillContext: BillContext?
    public var watchedMerchantContext: WatchedMerchantContext?
    public var createdAt: Date
    public var identityToken: String?
    public var profileAccessToken: String?

    public init(
        source: EmailMessageSourceReference,
        senderDomain: String?,
        subjectExcerpt: String?,
        snippetExcerpt: String?,
        bodyExcerpt: String,
        deterministicKindHint: ProposedRecordKind? = nil,
        matchedBillContext: BillContext? = nil,
        watchedMerchantContext: WatchedMerchantContext? = nil,
        createdAt: Date = Date(),
        identityToken: String? = nil,
        profileAccessToken: String? = nil
    ) {
        self.source = source
        self.senderDomain = senderDomain
        self.subjectExcerpt = subjectExcerpt
        self.snippetExcerpt = snippetExcerpt
        self.bodyExcerpt = bodyExcerpt
        self.deterministicKindHint = deterministicKindHint
        self.matchedBillContext = matchedBillContext
        self.watchedMerchantContext = watchedMerchantContext
        self.createdAt = createdAt
        self.identityToken = identityToken
        self.profileAccessToken = profileAccessToken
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
    public var transactionReference: String?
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
        transactionReference: String? = nil,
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
        self.transactionReference = transactionReference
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
            transactionReference: transactionReference,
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

@MainActor
public protocol AIAssistanceClient {
    func draftRecord(_ request: AIRecordDraftRequest) async throws -> AIRecordDraft
    func suggestCategory(_ request: AICategorySuggestionRequest) async throws -> AICategorySuggestion
    func suggestRecurringRecords(_ request: AIRecurringSuggestionRequest) async throws -> [AIRecurringSuggestion]
    func summarizeInsight(_ request: AIInsightSummaryRequest) async throws -> AIInsightSummary
}

public struct OpenAIEmailParsingConfiguration: Codable, Equatable, Sendable {
    public var defaultModel: String
    public var fallbackModel: String
    public var endpointPath: String

    public init(
        defaultModel: String = "gpt-5-mini",
        fallbackModel: String = "gpt-5",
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
