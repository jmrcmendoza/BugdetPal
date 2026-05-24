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
    case missingSupabaseConfiguration
    case missingProfileSession
    case invalidProfilePayload
    case emailConfirmationRequired(String)
    case supabaseRequestFailed(Int, String)
}

protocol LocalCredentialStore: Sendable {
    func savePassword(_ password: String) throws
    func hasPassword() throws -> Bool
    func validatePassword(_ password: String) throws -> Bool
    func deletePassword() throws
}

protocol ProfileSessionStore: Sendable {
    func saveSession(_ session: ProfileAuthSession) throws
    func loadSession() throws -> ProfileAuthSession?
    func deleteSession() throws
}

struct KeychainProfileSessionStore: ProfileSessionStore {
    var service: String = "BudgetPal"
    var account: String = "supabase-profile-session"

    func saveSession(_ session: ProfileAuthSession) throws {
        let data = try JSONEncoder().encode(session)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw BudgetPalServiceError.keychainWriteFailed(status)
        }
    }

    func loadSession() throws -> ProfileAuthSession? {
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
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw BudgetPalServiceError.keychainReadFailed(status)
        }
        return try JSONDecoder().decode(ProfileAuthSession.self, from: data)
    }

    func deleteSession() throws {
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

    func hasPassword() throws -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecItemNotFound {
            return false
        }
        guard status == errSecSuccess else {
            throw BudgetPalServiceError.keychainReadFailed(status)
        }
        return true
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

private struct GoogleOAuthTokenRefresher {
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

    var session: URLSession
    var tokenEndpointURL: URL = URL(string: "https://oauth2.googleapis.com/token")!

    func refresh(_ token: SecureToken, clientID: String) async throws -> SecureToken {
        guard let refreshToken = token.refreshToken else {
            throw OAuthConnectionFailure.expiredToken
        }

        var request = URLRequest(url: tokenEndpointURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody([
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ])

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw OAuthConnectionFailure.expiredToken
        }
        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
        guard let accessToken = tokenResponse.accessToken else {
            throw BudgetPalServiceError.missingOAuthToken
        }
        return SecureToken(
            accessToken: accessToken,
            refreshToken: tokenResponse.refreshToken ?? refreshToken,
            expiresAt: tokenResponse.expiresIn.map { Date().addingTimeInterval($0) }
        )
    }

    private static func formBody(_ values: [String: String]) -> Data {
        let body = values.map { key, value in
            "\(key.urlFormEncoded)=\(value.urlFormEncoded)"
        }
        .joined(separator: "&")
        return Data(body.utf8)
    }
}

struct SupabaseProfileSyncService: ProfileSyncService {
    private struct AuthRequest: Encodable {
        var email: String
        var password: String
    }

    private struct RefreshRequest: Encodable {
        var refresh_token: String
    }

    private struct AuthUser: Decodable {
        var id: String
        var email: String?
    }

    private struct AuthResponse: Decodable {
        var access_token: String?
        var refresh_token: String?
        var expires_in: TimeInterval?
        var user: AuthUser?
    }

    private struct SupabaseErrorResponse: Decodable {
        var msg: String?
        var message: String?
        var error: String?
        var error_description: String?
        var error_code: String?

        var displayMessage: String {
            msg ?? message ?? error_description ?? error ?? error_code ?? "Supabase request failed."
        }
    }

    private struct SyncRecordRow: Codable {
        var id: String
        var record_kind: String
        var trusted_record_id: String
        var updated_at: String
        var deleted_at: String?
        var device_id: String
        var schema_version: Int
        var payload: JSONValue?
    }

    private struct TombstoneRow: Codable {
        var id: String
        var record_kind: String
        var trusted_record_id: String
        var deleted_at: String
        var device_id: String
    }

    var supabaseURL: URL
    var anonKey: String
    var session: URLSession = .shared
    var encoder: JSONEncoder = JSONEncoder()
    var decoder: JSONDecoder = JSONDecoder()

    init(
        supabaseURL: URL = BudgetPalConfiguration.supabaseURL,
        anonKey: String = BudgetPalConfiguration.supabaseAnonKey,
        session: URLSession = .shared
    ) {
        self.supabaseURL = supabaseURL
        self.anonKey = anonKey
        self.session = session
    }

    func signUp(email: String, password: String) async throws -> ProfileAuthSession {
        try await auth(path: "signup", body: AuthRequest(email: email, password: password))
    }

    func signIn(email: String, password: String) async throws -> ProfileAuthSession {
        try await auth(path: "token?grant_type=password", body: AuthRequest(email: email, password: password))
    }

    func refreshSession(_ profileSession: ProfileAuthSession) async throws -> ProfileAuthSession {
        try await auth(path: "token?grant_type=refresh_token", body: RefreshRequest(refresh_token: profileSession.refreshToken))
    }

    func signOut(_ profileSession: ProfileAuthSession?) async throws {
        guard let profileSession else { return }
        var request = try authorizedRequest(path: "auth/v1/logout", token: profileSession.accessToken)
        request.httpMethod = "POST"
        _ = try await send(request)
    }

    func deleteAccount(session profileSession: ProfileAuthSession) async throws {
        var request = try authorizedRequest(path: "functions/v1/delete-account", token: profileSession.accessToken)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        _ = try await send(request)
    }

    func pullChanges(session profileSession: ProfileAuthSession, since cursor: Date?) async throws -> ProfileSyncChanges {
        let records = try await pullSyncRecords(session: profileSession, since: cursor)
        let tombstones = try await pullTombstones(session: profileSession, since: cursor)
        let changes = (records + tombstones).sorted { $0.updatedAt < $1.updatedAt }
        return ProfileSyncChanges(records: changes, serverCursor: changes.map(\.updatedAt).max())
    }

    private func pullSyncRecords(session profileSession: ProfileAuthSession, since cursor: Date?) async throws -> [ProfileSyncRecord] {
        var components = URLComponents(url: supabaseURL.appendingPathComponent("rest/v1/sync_records"), resolvingAgainstBaseURL: false)!
        var queryItems = [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "order", value: "updated_at.asc")
        ]
        if let cursor {
            queryItems.append(URLQueryItem(name: "updated_at", value: "gt.\(Self.isoString(cursor))"))
        }
        components.queryItems = queryItems
        var request = try authorizedRequest(url: components.url!, token: profileSession.accessToken)
        request.httpMethod = "GET"
        let data = try await send(request)
        let rows = try decoder.decode([SyncRecordRow].self, from: data)
        return try rows.map(Self.record(from:))
    }

    private func pullTombstones(session profileSession: ProfileAuthSession, since cursor: Date?) async throws -> [ProfileSyncRecord] {
        var components = URLComponents(url: supabaseURL.appendingPathComponent("rest/v1/sync_tombstones"), resolvingAgainstBaseURL: false)!
        var queryItems = [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "order", value: "deleted_at.asc")
        ]
        if let cursor {
            queryItems.append(URLQueryItem(name: "deleted_at", value: "gt.\(Self.isoString(cursor))"))
        }
        components.queryItems = queryItems
        var request = try authorizedRequest(url: components.url!, token: profileSession.accessToken)
        request.httpMethod = "GET"
        let data = try await send(request)
        let rows = try decoder.decode([TombstoneRow].self, from: data)
        return try rows.map(Self.record(from:))
    }

    func push(records: [ProfileSyncRecord], session profileSession: ProfileAuthSession) async throws -> ProfileSyncChanges {
        guard !records.isEmpty else {
            return ProfileSyncChanges(records: [], serverCursor: nil)
        }
        let active = records.filter { !$0.isDeleted }
        let deleted = records.filter(\.isDeleted)
        if !active.isEmpty {
            try await upsertSyncRows(active.map(Self.row(from:)), session: profileSession)
        }
        if !deleted.isEmpty {
            try await upsertTombstones(deleted.map(Self.tombstoneRow(from:)), session: profileSession)
            try await upsertSyncRows(deleted.map(Self.deletedRow(from:)), session: profileSession)
        }
        return ProfileSyncChanges(records: records, serverCursor: records.map(\.updatedAt).max())
    }

    private func upsertSyncRows(_ rows: [SyncRecordRow], session profileSession: ProfileAuthSession) async throws {
        var request = try authorizedRequest(path: "rest/v1/sync_records", token: profileSession.accessToken)
        request.httpMethod = "POST"
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        request.httpBody = try encoder.encode(rows)
        _ = try await send(request)
    }

    private func upsertTombstones(_ rows: [TombstoneRow], session profileSession: ProfileAuthSession) async throws {
        var request = try authorizedRequest(path: "rest/v1/sync_tombstones", token: profileSession.accessToken)
        request.httpMethod = "POST"
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        request.httpBody = try encoder.encode(rows)
        _ = try await send(request)
    }

    func exportUserData(session: ProfileAuthSession) async throws -> UserDataExportManifest {
        try UserDataExportManifest(id: UUID().uuidString, requestedAt: Date())
    }

    private func auth<Body: Encodable>(path: String, body: Body) async throws -> ProfileAuthSession {
        var request = try baseRequest(path: "auth/v1/\(path)")
        request.httpMethod = "POST"
        request.httpBody = try encoder.encode(body)
        let data = try await send(request)
        let response = try decoder.decode(AuthResponse.self, from: data)
        guard let user = response.user else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        guard let accessToken = response.access_token,
              let refreshToken = response.refresh_token else {
            throw BudgetPalServiceError.emailConfirmationRequired(response.user?.email ?? "")
        }
        return ProfileAuthSession(
            profileID: user.id,
            email: user.email ?? "",
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: response.expires_in.map { Date().addingTimeInterval($0) }
        )
    }

    private func baseRequest(path: String) throws -> URLRequest {
        guard !anonKey.contains("replace-with") else {
            throw BudgetPalServiceError.missingSupabaseConfiguration
        }
        var request = URLRequest(url: endpointURL(path: path))
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func endpointURL(path: String) -> URL {
        guard !path.isEmpty else { return supabaseURL }

        let parts = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let pathPart = parts.first.map(String.init) ?? ""
        var url = supabaseURL
        for component in pathPart.split(separator: "/", omittingEmptySubsequences: true) {
            url.appendPathComponent(String(component))
        }

        guard parts.count == 2 else { return url }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.query = String(parts[1])
        return components?.url ?? url
    }

    private func authorizedRequest(path: String, token: String) throws -> URLRequest {
        try authorizedRequest(url: supabaseURL.appendingPathComponent(path), token: token)
    }

    private func authorizedRequest(url: URL, token: String) throws -> URLRequest {
        var request = try baseRequest(path: "")
        request.url = url
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw BudgetPalServiceError.invalidHTTPResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? decoder.decode(SupabaseErrorResponse.self, from: data).displayMessage)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw BudgetPalServiceError.supabaseRequestFailed(http.statusCode, message)
        }
        return data.isEmpty ? Data("[]".utf8) : data
    }

    private static func row(from record: ProfileSyncRecord) throws -> SyncRecordRow {
        SyncRecordRow(
            id: record.id,
            record_kind: record.recordKind.rawValue,
            trusted_record_id: record.trustedRecordID,
            updated_at: isoString(record.updatedAt),
            deleted_at: record.deletedAt.map(isoString),
            device_id: record.deviceID,
            schema_version: record.schemaVersion,
            payload: try record.payloadData.map(JSONValue.init)
        )
    }

    private static func deletedRow(from record: ProfileSyncRecord) throws -> SyncRecordRow {
        SyncRecordRow(
            id: record.id,
            record_kind: record.recordKind.rawValue,
            trusted_record_id: record.trustedRecordID,
            updated_at: isoString(record.updatedAt),
            deleted_at: isoString(record.deletedAt ?? record.updatedAt),
            device_id: record.deviceID,
            schema_version: record.schemaVersion,
            payload: nil
        )
    }

    private static func tombstoneRow(from record: ProfileSyncRecord) throws -> TombstoneRow {
        TombstoneRow(
            id: record.id,
            record_kind: record.recordKind.rawValue,
            trusted_record_id: record.trustedRecordID,
            deleted_at: isoString(record.deletedAt ?? record.updatedAt),
            device_id: record.deviceID
        )
    }

    private static func record(from row: SyncRecordRow) throws -> ProfileSyncRecord {
        guard let kind = SyncableRecordKind(rawValue: row.record_kind),
              let updatedAt = ISO8601DateFormatter().date(from: row.updated_at) else {
            throw BudgetPalServiceError.invalidProfilePayload
        }
        return try ProfileSyncRecord(
            id: row.id,
            recordKind: kind,
            trustedRecordID: row.trusted_record_id,
            updatedAt: updatedAt,
            deletedAt: row.deleted_at.flatMap { ISO8601DateFormatter().date(from: $0) },
            deviceID: row.device_id,
            schemaVersion: row.schema_version,
            payloadData: try row.payload?.data()
        )
    }

    private static func record(from row: TombstoneRow) throws -> ProfileSyncRecord {
        guard let kind = SyncableRecordKind(rawValue: row.record_kind),
              let deletedAt = ISO8601DateFormatter().date(from: row.deleted_at) else {
            throw BudgetPalServiceError.invalidProfilePayload
        }
        return try ProfileSyncRecord(
            id: row.id,
            recordKind: kind,
            trustedRecordID: row.trusted_record_id,
            updatedAt: deletedAt,
            deletedAt: deletedAt,
            deviceID: row.device_id,
            payloadData: nil
        )
    }

    private static func isoString(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}

enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    init(_ data: Data) throws {
        let object = try JSONSerialization.jsonObject(with: data)
        self = try Self.object(from: object)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value): try container.encode(value)
        case let .number(value): try container.encode(value)
        case let .bool(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    func data() throws -> Data {
        try JSONSerialization.data(withJSONObject: FoundationObject)
    }

    private var FoundationObject: Any {
        switch self {
        case let .string(value): return value
        case let .number(value): return value
        case let .bool(value): return value
        case let .object(value): return value.mapValues(\.FoundationObject)
        case let .array(value): return value.map(\.FoundationObject)
        case .null: return NSNull()
        }
    }

    private static func object(from value: Any) throws -> JSONValue {
        switch value {
        case let value as String:
            return .string(value)
        case let value as NSNumber:
            if CFGetTypeID(value) == CFBooleanGetTypeID() {
                return .bool(value.boolValue)
            }
            return .number(value.doubleValue)
        case let value as [String: Any]:
            return .object(try value.mapValues(object(from:)))
        case let value as [Any]:
            return .array(try value.map(object(from:)))
        case is NSNull:
            return .null
        default:
            throw BudgetPalServiceError.invalidProfilePayload
        }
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
    var clientID: String = BudgetPalConfiguration.gmailOAuthClientID

    func fetchMessages(boundary: EmailSyncBoundary) async throws -> [GmailMessageEnvelope] {
        let accessToken = try await currentAccessToken()

        let listedMessages = try await listMessages(boundary: boundary, accessToken: accessToken)
        var envelopes: [GmailMessageEnvelope] = []
        for listedMessage in listedMessages {
            let response = try await getMessage(id: listedMessage.id, accessToken: accessToken)
            if let envelope = try makeEnvelope(from: response) {
                envelopes.append(envelope)
            }
        }
        return envelopes
    }

    private func currentAccessToken() async throws -> String {
        guard let token = try tokenStore.loadToken(for: tokenKey) else {
            throw BudgetPalServiceError.gmailNotConnected
        }
        guard token.needsRefresh else {
            return token.accessToken
        }
        let refreshedToken = try await GoogleOAuthTokenRefresher(session: session).refresh(token, clientID: clientID)
        try tokenStore.saveToken(refreshedToken, for: tokenKey)
        return refreshedToken.accessToken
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
    private let clientID = BudgetPalConfiguration.gmailOAuthClientID

    init(tokenStore: TokenStore = KeychainTokenStore(), session: URLSession = .shared) {
        self.tokenStore = tokenStore
        self.session = session
    }

    func connectionState() async -> OAuthConnectionState {
        do {
            guard let token = try tokenStore.loadToken(for: tokenKey) else {
                return .disconnected
            }
            if token.needsRefresh {
                do {
                    let refreshedToken = try await GoogleOAuthTokenRefresher(session: session).refresh(token, clientID: clientID)
                    try tokenStore.saveToken(refreshedToken, for: tokenKey)
                } catch {
                    return .failed(.expiredToken)
                }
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
                    } else if deterministic.kind != .bill {
                        skippedNonBill += 1
                    } else if deterministic.amount == nil || deterministic.dueDate == nil {
                        skippedMissingAmount += 1
                    }
                    aiFallbackEnvelopes.append(envelope)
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
    func fetchFeatureFlags(identityToken: String?, profileAccessToken: String?) async throws -> AIBetaFeatureFlags
}

struct HTTPAIBetaFeatureFlagClient: AIBetaFeatureFlagClient {
    var endpointURL: URL?
    var session: URLSession = .shared

    func fetchFeatureFlags(identityToken: String?, profileAccessToken: String?) async throws -> AIBetaFeatureFlags {
        guard let endpointURL else {
            throw BudgetPalServiceError.missingAIEndpoint
        }
        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(AIBetaFeatureFlagRequest(
            identityToken: identityToken,
            profileAccessToken: profileAccessToken
        ))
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
