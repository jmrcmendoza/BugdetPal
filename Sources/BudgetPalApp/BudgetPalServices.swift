import BudgetPalCore
import Foundation
import Security

enum BudgetPalServiceError: Error, Equatable {
    case keychainWriteFailed(OSStatus)
    case keychainReadFailed(OSStatus)
    case missingAIEndpoint
    case invalidHTTPResponse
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
            "subscription"
        ]
        let matches = keywords.filter { text.contains($0) }
        return matches.isEmpty ? .ignored(reasons: ["no_finance_keyword"]) : .included(reasons: matches)
    }
}

struct DeterministicEmailSyncPipeline: EmailSyncService {
    var gmailClient: GmailClient
    var discoveryService: EmailDiscoveryService

    func scan(boundary: EmailSyncBoundary) async throws -> [ProposedFinancialRecord] {
        let envelopes = try await gmailClient.fetchMessages(boundary: boundary)
        var proposals: [ProposedFinancialRecord] = []
        for envelope in envelopes {
            switch discoveryService.classify(envelope.candidate) {
            case .included:
                proposals.append(try DeterministicEmailParser.parse(
                    candidate: envelope.candidate,
                    content: envelope.content
                ))
            case .ignored:
                continue
            }
        }
        return proposals
    }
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
