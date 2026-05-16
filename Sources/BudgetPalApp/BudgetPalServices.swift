import BudgetPalCore
import AuthenticationServices
import CryptoKit
import Foundation
import Security

enum BudgetPalServiceError: Error, Equatable {
    case keychainWriteFailed(OSStatus)
    case keychainReadFailed(OSStatus)
    case keychainDeleteFailed(OSStatus)
    case missingAIEndpoint
    case missingSharedPatternEndpoint
    case invalidHTTPResponse
    case missingExchangeRate
    case oauthCancelled
    case missingOAuthCode
    case invalidOAuthState
    case missingOAuthWindow
    case missingOAuthToken
    case gmailNotConnected
    case gmailMessageBodyMissing
}

protocol LocalCredentialStore: Sendable {
    func savePassword(_ password: String) throws
    func validatePassword(_ password: String) throws -> Bool
    func deletePassword() throws
}

struct KeychainLocalCredentialStore: LocalCredentialStore {
    private struct CredentialRecord: Codable {
        var salt: String
        var passwordHash: String
    }

    var service: String = "BudgetPal"
    var account: String = "local-app-lock"

    func savePassword(_ password: String) throws {
        let salt = UUID().uuidString
        let record = CredentialRecord(salt: salt, passwordHash: Self.hash(password: password, salt: salt))
        let data = try JSONEncoder().encode(record)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw BudgetPalServiceError.keychainWriteFailed(status)
        }
    }

    func validatePassword(_ password: String) throws -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return false
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw BudgetPalServiceError.keychainReadFailed(status)
        }
        let record = try JSONDecoder().decode(CredentialRecord.self, from: data)
        return Self.hash(password: password, salt: record.salt) == record.passwordHash
    }

    func deletePassword() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw BudgetPalServiceError.keychainDeleteFailed(status)
        }
    }

    private static func hash(password: String, salt: String) -> String {
        let data = Data("\(salt):\(password)".utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

struct KeychainTokenStore: TokenStore {
    var service: String = "BudgetPal"

    func saveToken(_ token: SecureToken, for key: String) throws {
        let data = try JSONEncoder().encode(token)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)

        var item = query
        item[kSecValueData as String] = data
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw BudgetPalServiceError.keychainWriteFailed(status)
        }
    }

    func loadToken(for key: String) throws -> SecureToken? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw BudgetPalServiceError.keychainReadFailed(status)
        }
        return try JSONDecoder().decode(SecureToken.self, from: data)
    }

    func deleteToken(for key: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

struct GmailAPIClient: GmailClient {
    private struct ListResponse: Decodable {
        var messages: [ListedMessage]?
    }

    private struct ListedMessage: Decodable {
        var id: String
    }

    private struct MessageResponse: Decodable {
        var id: String
        var threadId: String?
        var internalDate: String?
        var snippet: String?
        var payload: MessagePart?
    }

    struct MessagePart: Decodable {
        var mimeType: String?
        var filename: String?
        var headers: [Header]?
        var body: MessageBody?
        var parts: [MessagePart]?
    }

    struct Header: Decodable {
        var name: String
        var value: String
    }

    struct MessageBody: Decodable {
        var data: String?
    }

    var tokenStore: TokenStore = KeychainTokenStore()
    var session: URLSession = .shared
    var tokenKey: String = "gmail-oauth"

    func fetchMessages(boundary: EmailSyncBoundary) async throws -> [GmailMessageEnvelope] {
        guard let token = try tokenStore.loadToken(for: tokenKey) else {
            throw BudgetPalServiceError.gmailNotConnected
        }
        if let expiresAt = token.expiresAt, expiresAt <= Date() {
            throw OAuthConnectionFailure.expiredToken
        }

        let listedMessages = try await listMessages(boundary: boundary, accessToken: token.accessToken)
        var envelopes: [GmailMessageEnvelope] = []
        for listedMessage in listedMessages {
            let response = try await getMessage(id: listedMessage.id, accessToken: token.accessToken)
            if let envelope = try makeEnvelope(from: response) {
                envelopes.append(envelope)
            }
        }
        return envelopes
    }

    private func listMessages(boundary: EmailSyncBoundary, accessToken: String) async throws -> [ListedMessage] {
        var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages")!
        var queryItems = [
            URLQueryItem(name: "maxResults", value: "\(boundary.maxMessages)"),
            URLQueryItem(name: "includeSpamTrash", value: "false")
        ]
        if let query = boundary.providerQuery {
            queryItems.append(URLQueryItem(name: "q", value: query))
        }
        for labelID in boundary.includedLabelIDs {
            queryItems.append(URLQueryItem(name: "labelIds", value: labelID))
        }
        components.queryItems = queryItems

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        return try JSONDecoder().decode(ListResponse.self, from: data).messages ?? []
    }

    private func getMessage(id: String, accessToken: String) async throws -> MessageResponse {
        var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages/\(id)")!
        components.queryItems = [URLQueryItem(name: "format", value: "full")]

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        return try JSONDecoder().decode(MessageResponse.self, from: data)
    }

    private func makeEnvelope(from response: MessageResponse) throws -> GmailMessageEnvelope? {
        guard let payload = response.payload else { return nil }
        let headers = payload.headers ?? []
        let sender = header("From", in: headers) ?? ""
        let subject = header("Subject", in: headers) ?? ""
        let receivedAt = response.internalDate
            .flatMap(Double.init)
            .map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()
        let body = GmailMessageBodyDecoder.decodedBody(from: payload)
        let contentText = body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? response.snippet ?? "" : body
        guard !contentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "gmail-connected-account",
            messageID: response.id,
            threadID: response.threadId,
            internalDate: receivedAt,
            senderDomain: senderDomain(from: sender),
            subjectHash: hash(subject)
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: sender,
            subject: subject,
            receivedAt: receivedAt,
            snippet: response.snippet,
            discoveryReasons: ["gmail-sync"]
        )
        return GmailMessageEnvelope(candidate: candidate, content: try EmailMessageContent(bodyText: contentText))
    }

    private func header(_ name: String, in headers: [Header]) -> String? {
        headers.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    private func senderDomain(from sender: String) -> String? {
        guard let atIndex = sender.lastIndex(of: "@") else { return nil }
        let domain = sender[sender.index(after: atIndex)...]
            .trimmingCharacters(in: CharacterSet(charactersIn: " <>"))
        return domain.isEmpty ? nil : domain.lowercased()
    }

    private func hash(_ value: String) -> String? {
        guard !value.isEmpty else { return nil }
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

}

enum GmailMessageBodyDecoder {
    static func decodedBody(from part: GmailAPIClient.MessagePart) -> String {
        var chunks: [String] = []
        if let mimeType = part.mimeType?.lowercased(),
           let data = part.body?.data,
           let decoded = decodeBase64URL(data) {
            if mimeType == "text/plain" {
                chunks.append(decoded)
            } else if mimeType == "text/html" {
                chunks.append(stripHTML(decoded))
            }
        }
        for child in part.parts ?? [] {
            let childBody = decodedBody(from: child)
            if !childBody.isEmpty {
                chunks.append(childBody)
            }
        }
        return chunks.joined(separator: "\n")
    }

    private static func stripHTML(_ value: String) -> String {
        let withoutScripts = value.replacingOccurrences(
            of: #"(?is)<(script|style)\b[^>]*>.*?</\1>"#,
            with: " ",
            options: .regularExpression
        )
        let withLineBreaks = withoutScripts.replacingOccurrences(
            of: #"(?i)<\s*(br|/p|/div|/tr|/li)\b[^>]*>"#,
            with: "\n",
            options: .regularExpression
        )
        let withoutTags = withLineBreaks.replacingOccurrences(
            of: #"<[^>]+>"#,
            with: " ",
            options: .regularExpression
        )
        return withoutTags
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: #"[\t ]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\n\s*\n+"#, with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeBase64URL(_ value: String) -> String? {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padding = base64.count % 4
        if padding > 0 {
            base64.append(String(repeating: "=", count: 4 - padding))
        }
        guard let data = Data(base64Encoded: base64) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

@MainActor
final class NativeGmailOAuthManager: NSObject, GmailOAuthManaging, ASWebAuthenticationPresentationContextProviding {
    private struct TokenResponse: Decodable {
        var accessToken: String?
        var refreshToken: String?
        var expiresIn: TimeInterval?

        private enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
        }
    }

    private struct UserInfoResponse: Decodable {
        var sub: String?
        var email: String?
    }

    private let tokenStore: TokenStore
    private let session: URLSession
    private var authSession: ASWebAuthenticationSession?
    private let tokenKey = "gmail-oauth"

    init(tokenStore: TokenStore = KeychainTokenStore(), session: URLSession = .shared) {
        self.tokenStore = tokenStore
        self.session = session
    }

    func connectionState() async -> OAuthConnectionState {
        do {
            guard let token = try tokenStore.loadToken(for: tokenKey) else {
                return .disconnected
            }
            if let expiresAt = token.expiresAt, expiresAt <= Date() {
                return .failed(.expiredToken)
            }
            return .connected(provider: .gmail, accountIdentifierHash: "stored-token", connectedAt: Date())
        } catch {
            return .failed(.unknown)
        }
    }

    func connect(configuration: GmailOAuthConfiguration) async throws -> OAuthConnectionState {
        let verifier = Self.randomURLSafeString(byteCount: 32)
        let challenge = Self.codeChallenge(for: verifier)
        let state = Self.randomURLSafeString(byteCount: 24)
        let redirectURI = configuration.redirectURI
        let scopes = configuration.scopes.map(\.rawValue).joined(separator: " ")

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent")
        ]

        guard let authorizationURL = components.url else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }

        let callbackURL = try await authenticate(url: authorizationURL, callbackScheme: BudgetPalConfiguration.gmailOAuthRedirectScheme)
        guard let callbackComponents = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let returnedState = callbackComponents.queryItems?.first(where: { $0.name == "state" })?.value,
              returnedState == state else {
            throw BudgetPalServiceError.invalidOAuthState
        }
        guard let code = callbackComponents.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw BudgetPalServiceError.missingOAuthCode
        }

        let token = try await exchangeCode(
            code,
            verifier: verifier,
            redirectURI: redirectURI,
            clientID: configuration.clientID
        )
        try tokenStore.saveToken(token, for: tokenKey)
        let accountHash = try await accountIdentifierHash(accessToken: token.accessToken)
        return .connected(provider: .gmail, accountIdentifierHash: accountHash, connectedAt: Date())
    }

    func disconnect() async throws -> OAuthConnectionState {
        try tokenStore.deleteToken(for: tokenKey)
        return .disconnected
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        #if os(iOS)
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
        #else
        return NSApplication.shared.windows.first ?? ASPresentationAnchor()
        #endif
    }

    private func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { callbackURL, error in
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if error != nil {
                    continuation.resume(throwing: BudgetPalServiceError.oauthCancelled)
                } else {
                    continuation.resume(throwing: BudgetPalServiceError.missingOAuthCode)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            authSession = session
            session.start()
        }
    }

    private func exchangeCode(
        _ code: String,
        verifier: String,
        redirectURI: String,
        clientID: String
    ) async throws -> SecureToken {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody([
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI
        ])

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
        guard let accessToken = tokenResponse.accessToken else {
            throw BudgetPalServiceError.missingOAuthToken
        }
        return SecureToken(
            accessToken: accessToken,
            refreshToken: tokenResponse.refreshToken,
            expiresAt: tokenResponse.expiresIn.map { Date().addingTimeInterval($0) }
        )
    }

    private func accountIdentifierHash(accessToken: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://openidconnect.googleapis.com/v1/userinfo")!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        let userInfo = try JSONDecoder().decode(UserInfoResponse.self, from: data)
        let identifier = userInfo.sub ?? userInfo.email ?? accessToken
        return SHA256.hash(data: Data(identifier.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func randomURLSafeString(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncodedString()
    }

    private static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64URLEncodedString()
    }

    private static func formBody(_ values: [String: String]) -> Data {
        let body = values.map { key, value in
            "\(key.urlFormEncoded)=\(value.urlFormEncoded)"
        }
        .joined(separator: "&")
        return Data(body.utf8)
    }
}

struct KeywordFinanceEmailDiscoveryService: EmailDiscoveryService {
    func classify(_ candidate: FinanceEmailCandidate) -> FinanceEmailClassification {
        let text = [
            candidate.sender,
            candidate.subject,
            candidate.snippet ?? ""
        ].joined(separator: " ").lowercased()
        let keywords = [
            "receipt",
            "invoice",
            "bill",
            "statement",
            "payment",
            "refund",
            "payroll",
            "deposit",
            "subscription",
            "purchase",
            "purchased",
            "order",
            "charged",
            "paid",
            "total",
            "delivery",
            "delivered",
            "transaction",
            "checkout"
        ]
        let matches = keywords.filter { text.contains($0) }
        return matches.isEmpty ? .ignored(reasons: ["no_finance_keyword"]) : .included(reasons: matches)
    }
}

struct DeterministicEmailSyncPipeline: EmailSyncService {
    var gmailClient: GmailClient
    var discoveryService: EmailDiscoveryService
    var parserPatterns: [ParserPattern] = []

    func scan(boundary: EmailSyncBoundary) async throws -> [ProposedFinancialRecord] {
        try await scanWithReport(boundary: boundary).proposals
    }

    func scanWithReport(boundary: EmailSyncBoundary) async throws -> EmailSyncScanReport {
        let envelopes = try await gmailClient.fetchMessages(boundary: boundary)
        var proposals: [ProposedFinancialRecord] = []
        var includedCandidates = 0
        var ignoredCandidates = 0
        var skippedMissingAmount = 0
        var skippedNonBill = 0
        var aiFallbackEnvelopes: [GmailMessageEnvelope] = []
        for envelope in envelopes {
            switch discoveryService.classify(envelope.candidate) {
            case .included:
                includedCandidates += 1
                if let patternProposal = try ParserPatternEngine.apply(
                    patterns: parserPatterns,
                    candidate: envelope.candidate,
                    content: envelope.content
                ) {
                    if isReviewableRecord(patternProposal) {
                        proposals.append(patternProposal)
                    } else {
                        skippedNonBill += 1
                        aiFallbackEnvelopes.append(envelope)
                    }
                } else {
                    let deterministic = try DeterministicEmailParser.parse(
                        candidate: envelope.candidate,
                        content: envelope.content
                    )
                    if isMarketplacePurchaseEmail(envelope) {
                        skippedNonBill += 1
                        aiFallbackEnvelopes.append(envelope)
                    } else if isReviewableDeterministicBill(deterministic) {
                        proposals.append(deterministic)
                    } else if deterministic.kind != .bill {
                        skippedNonBill += 1
                        aiFallbackEnvelopes.append(envelope)
                    } else if deterministic.amount == nil || deterministic.dueDate == nil {
                        skippedMissingAmount += 1
                        aiFallbackEnvelopes.append(envelope)
                    }
                }
            case .ignored:
                ignoredCandidates += 1
                continue
            }
        }
        return EmailSyncScanReport(
            fetchedMessages: envelopes.count,
            includedCandidates: includedCandidates,
            ignoredCandidates: ignoredCandidates,
            skippedMissingAmount: skippedMissingAmount,
            skippedNonBill: skippedNonBill,
            proposedRecords: proposals.count,
            proposals: proposals,
            aiFallbackEnvelopes: aiFallbackEnvelopes
        )
    }

    private func isReviewableBill(_ proposal: ProposedFinancialRecord) -> Bool {
        proposal.kind == .bill && proposal.amount != nil
    }

    private func isReviewableDeterministicBill(_ proposal: ProposedFinancialRecord) -> Bool {
        guard isReviewableBill(proposal) else { return false }
        if proposal.dueDate != nil {
            return true
        }
        return proposal.billAmountType == .variableEstimate &&
            proposal.billSpendingTreatment == .expensesTrackedSeparately &&
            proposal.confidence.reasons.contains("credit-card-statement")
    }

    private func isReviewableRecord(_ proposal: ProposedFinancialRecord) -> Bool {
        (proposal.kind == .bill || proposal.kind == .expense) && proposal.amount != nil
    }

    private func isMarketplacePurchaseEmail(_ envelope: GmailMessageEnvelope) -> Bool {
        let text = [
            envelope.candidate.sender,
            envelope.candidate.subject,
            envelope.candidate.snippet ?? "",
            envelope.content.bodyText
        ].joined(separator: " ").lowercased()
        let purchaseSignals = [
            "order",
            "receipt",
            "purchase",
            "purchased",
            "checkout",
            "delivery",
            "delivered",
            "shipping",
            "items",
            "order total",
            "grand total",
            "total paid",
            "delivery fee"
        ]
        return purchaseSignals.contains { text.contains($0) }
    }
}

struct EmailSyncScanReport: Equatable {
    var fetchedMessages: Int
    var includedCandidates: Int
    var ignoredCandidates: Int
    var skippedMissingAmount: Int
    var skippedNonBill: Int
    var proposedRecords: Int
    var proposals: [ProposedFinancialRecord]
    var aiFallbackEnvelopes: [GmailMessageEnvelope] = []
}

struct HTTPAIEmailParsingClient: AIEmailParsingClient {
    var endpointURL: URL?
    var session: URLSession = .shared

    func parse(_ request: AIEmailParsingRequest) async throws -> AIEmailParsingResponse {
        guard let endpointURL else {
            throw BudgetPalServiceError.missingAIEndpoint
        }

        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        urlRequest.httpBody = try encoder.encode(request)

        let (data, response) = try await session.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AIEmailParsingResponse.self, from: data)
    }
}

struct HTTPAIAssistanceClient: AIAssistanceClient {
    private struct Envelope<Payload: Encodable>: Encodable {
        var task: AIAssistanceTask
        var payload: Payload
    }

    var endpointURL: URL?
    var session: URLSession = .shared

    func draftRecord(_ request: AIRecordDraftRequest) async throws -> AIRecordDraft {
        try await send(task: .recordDraft, payload: request)
    }

    func suggestCategory(_ request: AICategorySuggestionRequest) async throws -> AICategorySuggestion {
        try await send(task: .categorySuggestion, payload: request)
    }

    func suggestRecurringRecords(_ request: AIRecurringSuggestionRequest) async throws -> [AIRecurringSuggestion] {
        try await send(task: .recurringSuggestion, payload: request)
    }

    func summarizeInsight(_ request: AIInsightSummaryRequest) async throws -> AIInsightSummary {
        try await send(task: .insightSummary, payload: request)
    }

    private func send<Request: Encodable, Response: Decodable>(
        task: AIAssistanceTask,
        payload: Request
    ) async throws -> Response {
        guard let endpointURL else {
            throw BudgetPalServiceError.missingAIEndpoint
        }

        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        urlRequest.httpBody = try encoder.encode(Envelope(task: task, payload: payload))

        let (data, response) = try await session.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Response.self, from: data)
    }
}

protocol ExchangeRateClient: Sendable {
    func fetchRate(from baseCurrencyCode: String, to quoteCurrencyCode: String) async throws -> ExchangeRate
}

protocol AIBetaFeatureFlagClient: Sendable {
    func fetchFeatureFlags(identityToken: String?) async throws -> AIBetaFeatureFlags
}

struct HTTPAIBetaFeatureFlagClient: AIBetaFeatureFlagClient {
    var endpointURL: URL?
    var session: URLSession = .shared

    func fetchFeatureFlags(identityToken: String?) async throws -> AIBetaFeatureFlags {
        guard let endpointURL else {
            throw BudgetPalServiceError.missingAIEndpoint
        }
        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(AIBetaFeatureFlagRequest(identityToken: identityToken))
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        return try JSONDecoder().decode(AIBetaFeatureFlags.self, from: data)
    }
}

protocol SharedPatternService: Sendable {
    func fetchApprovedPatterns(provider: EmailProviderKind, countryCode: String) async throws -> [ParserPattern]
    func submitPatternContribution(_ submission: SanitizedPatternSubmission) async throws
}

struct HTTPSharedPatternService: SharedPatternService {
    var baseURL: URL?
    var session: URLSession = .shared

    func fetchApprovedPatterns(provider: EmailProviderKind, countryCode: String) async throws -> [ParserPattern] {
        guard let baseURL else { throw BudgetPalServiceError.missingSharedPatternEndpoint }
        var components = URLComponents(url: baseURL.appendingPathComponent("patterns"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "provider", value: provider.rawValue),
            URLQueryItem(name: "country", value: countryCode)
        ]
        let (data, response) = try await session.data(from: components.url!)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ParserPattern].self, from: data)
    }

    func submitPatternContribution(_ submission: SanitizedPatternSubmission) async throws {
        guard let baseURL else { throw BudgetPalServiceError.missingSharedPatternEndpoint }
        var request = URLRequest(url: baseURL.appendingPathComponent("patterns").appendingPathComponent("submissions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(submission)
        let (_, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
    }
}

struct FrankfurterExchangeRateClient: ExchangeRateClient {
    var baseURL = URL(string: "https://api.frankfurter.dev/v2/rate")!
    var session: URLSession = .shared

    func fetchRate(from baseCurrencyCode: String, to quoteCurrencyCode: String) async throws -> ExchangeRate {
        let base = baseCurrencyCode.uppercased()
        let quote = quoteCurrencyCode.uppercased()
        if base == quote {
            return ExchangeRate(baseCurrencyCode: base, quoteCurrencyCode: quote, rate: 1)
        }

        let url = baseURL
            .appendingPathComponent(base)
            .appendingPathComponent(quote)
        let (data, response) = try await session.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }

        let payload = try JSONDecoder().decode(FrankfurterRateResponse.self, from: data)
        guard let decimal = Decimal(string: "\(payload.rate)") else {
            throw BudgetPalServiceError.missingExchangeRate
        }
        return ExchangeRate(
            baseCurrencyCode: base,
            quoteCurrencyCode: quote,
            rate: decimal,
            provider: "Frankfurter"
        )
    }
}

private struct FrankfurterRateResponse: Decodable {
    var rate: Double
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private extension String {
    var urlFormEncoded: String {
        addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? self
    }
}
