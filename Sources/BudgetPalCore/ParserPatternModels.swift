import Foundation

public enum ParserPatternError: Error, Equatable {
    case emptyPatternField
    case invalidPatternConfidence
    case unsafePatternContent
    case unsupportedPattern
}

public enum ParserPatternSource: String, Codable, Equatable, Sendable {
    case local
    case community
    case userSubmitted
    case curated
}

public enum ParserPatternApprovalState: String, Codable, Equatable, Sendable {
    case local
    case pending
    case approved
    case rejected
}

public struct ParserPatternMatch: Codable, Equatable, Sendable {
    public var provider: EmailProviderKind
    public var senderDomain: String
    public var subjectKeywords: [String]
    public var bodyKeywords: [String]
    public var countryCode: String?
    public var currencyCode: String?

    public init(
        provider: EmailProviderKind,
        senderDomain: String,
        subjectKeywords: [String] = [],
        bodyKeywords: [String] = [],
        countryCode: String? = nil,
        currencyCode: String? = nil
    ) throws {
        try Self.validateSanitized(senderDomain)
        for value in subjectKeywords + bodyKeywords + [countryCode, currencyCode].compactMap({ $0 }) {
            try Self.validateSanitized(value)
        }

        self.provider = provider
        self.senderDomain = senderDomain.lowercased()
        self.subjectKeywords = subjectKeywords.map { $0.lowercased() }
        self.bodyKeywords = bodyKeywords.map { $0.lowercased() }
        self.countryCode = countryCode?.uppercased()
        self.currencyCode = currencyCode?.uppercased()
    }

    static func validateSanitized(_ value: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ParserPatternError.emptyPatternField
        }
        let forbiddenPatterns = [
            #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
            #"\b(?:acct|account|card|ending)\s*(?:no\.?|number|#)?\s*[:\-]?\s*\d{3,}"#,
            #"\b\d{8,}\b"#,
            #"\b(?:total|amount|balance|paid|due)\s*[:\-]?\s*[₱$]?\s*\d+(?:[.,]\d{2})?\b"#
        ]
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        for pattern in forbiddenPatterns {
            let regex = try NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            if regex.firstMatch(in: trimmed, range: range) != nil {
                throw ParserPatternError.unsafePatternContent
            }
        }
    }
}

public struct ParserPatternExtraction: Codable, Equatable, Sendable {
    public var recordKind: ProposedRecordKind
    public var amountLabel: String
    public var dateLabel: String
    public var payeeFallback: String
    public var categoryHint: String?

    public init(
        recordKind: ProposedRecordKind,
        amountLabel: String,
        dateLabel: String,
        payeeFallback: String,
        categoryHint: String? = nil
    ) throws {
        for value in [amountLabel, dateLabel, payeeFallback] + [categoryHint].compactMap({ $0 }) {
            try ParserPatternMatch.validateSanitized(value)
        }

        self.recordKind = recordKind
        self.amountLabel = amountLabel
        self.dateLabel = dateLabel
        self.payeeFallback = payeeFallback
        self.categoryHint = categoryHint
    }
}

public struct ParserPattern: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var version: Int
    public var match: ParserPatternMatch
    public var extraction: ParserPatternExtraction
    public var source: ParserPatternSource
    public var approvalState: ParserPatternApprovalState
    public var confidence: Decimal
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        version: Int = 1,
        match: ParserPatternMatch,
        extraction: ParserPatternExtraction,
        source: ParserPatternSource = .local,
        approvalState: ParserPatternApprovalState = .local,
        confidence: Decimal = 0.75,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) throws {
        guard confidence >= 0, confidence <= 1 else {
            throw ParserPatternError.invalidPatternConfidence
        }
        self.id = id
        self.version = version
        self.match = match
        self.extraction = extraction
        self.source = source
        self.approvalState = approvalState
        self.confidence = confidence
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct SanitizedPatternSubmission: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var pattern: ParserPattern
    public var submittedAt: Date

    public init(id: UUID = UUID(), pattern: ParserPattern, submittedAt: Date = Date()) throws {
        guard pattern.approvalState == .pending else {
            throw ParserPatternError.unsupportedPattern
        }
        self.id = id
        self.pattern = pattern
        self.submittedAt = submittedAt
    }
}

public enum ParserPatternEngine {
    public static func apply(
        patterns: [ParserPattern],
        candidate: FinanceEmailCandidate,
        content: EmailMessageContent,
        now: Date = Date()
    ) throws -> ProposedFinancialRecord? {
        let approved = patterns.filter { $0.approvalState == .approved || $0.approvalState == .local }
        guard let pattern = approved.first(where: { matches($0, candidate: candidate, content: content) }) else {
            return nil
        }
        guard let amount = amount(after: pattern.extraction.amountLabel, in: content.bodyText) else {
            return nil
        }
        let parsedDate = date(after: pattern.extraction.dateLabel, in: content.bodyText)
        let confidence = try ParserConfidence(score: pattern.confidence, reasons: ["parser-pattern", pattern.match.senderDomain])
        return try ProposedFinancialRecord(
            kind: pattern.extraction.recordKind,
            source: candidate.source,
            parserIdentifier: "parser-pattern-v\(pattern.version)",
            amount: amount,
            occurredAt: pattern.extraction.recordKind == .bill ? nil : parsedDate ?? candidate.receivedAt,
            dueDate: pattern.extraction.recordKind == .bill ? parsedDate : nil,
            merchantOrPayee: pattern.extraction.payeeFallback,
            categoryHint: pattern.extraction.categoryHint,
            paymentState: pattern.extraction.recordKind == .bill ? .unpaid : nil,
            confidence: confidence,
            createdAt: now
        )
    }

    public static func contributionCandidate(
        from proposal: ProposedFinancialRecord,
        countryCode: String = "PH"
    ) throws -> SanitizedPatternSubmission? {
        guard let senderDomain = proposal.source.senderDomain,
              let payee = proposal.merchantOrPayee,
              let amount = proposal.amount else {
            return nil
        }
        let pattern = try ParserPattern(
            match: ParserPatternMatch(
                provider: proposal.source.provider,
                senderDomain: senderDomain,
                subjectKeywords: [],
                bodyKeywords: [],
                countryCode: countryCode,
                currencyCode: amount.currencyCode
            ),
            extraction: ParserPatternExtraction(
                recordKind: proposal.kind,
                amountLabel: "total",
                dateLabel: proposal.kind == .bill ? "due date" : "date",
                payeeFallback: payee,
                categoryHint: proposal.categoryHint
            ),
            source: .userSubmitted,
            approvalState: .pending,
            confidence: max(proposal.confidence.score, Decimal(0.75))
        )
        return try SanitizedPatternSubmission(pattern: pattern)
    }

    private static func matches(_ pattern: ParserPattern, candidate: FinanceEmailCandidate, content: EmailMessageContent) -> Bool {
        guard pattern.match.provider == candidate.source.provider,
              candidate.source.senderDomain?.lowercased() == pattern.match.senderDomain else {
            return false
        }
        let subject = candidate.subject.lowercased()
        let body = content.bodyText.lowercased()
        return pattern.match.subjectKeywords.allSatisfy { subject.contains($0) } &&
            pattern.match.bodyKeywords.allSatisfy { body.contains($0) }
    }

    private static func amount(after label: String, in text: String) -> Money? {
        let escaped = NSRegularExpression.escapedPattern(for: label)
        let pattern = #"(?i)\#(escaped)[^\d₱$]{0,24}[₱$]?\s*([0-9]+(?:,[0-9]{3})*(?:\.[0-9]{2})?)"#
        guard let match = firstMatch(pattern: pattern, in: text) else { return nil }
        let value = match[1].replacingOccurrences(of: ",", with: "")
        guard let decimal = Decimal(string: value), decimal > 0 else { return nil }
        return Money(amount: decimal)
    }

    private static func date(after label: String, in text: String) -> Date? {
        let escaped = NSRegularExpression.escapedPattern(for: label)
        let pattern = #"(?i)\#(escaped)[^\d]{0,24}([0-9]{4}-[0-9]{2}-[0-9]{2})"#
        guard let match = firstMatch(pattern: pattern, in: text) else { return nil }
        return ISO8601DateFormatter().date(from: "\(match[1])T00:00:00Z")
    }

    private static func firstMatch(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            guard let range = Range(match.range(at: index), in: text) else { return "" }
            return String(text[range])
        }
    }
}
