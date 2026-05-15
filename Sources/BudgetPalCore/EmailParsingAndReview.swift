import Foundation

public enum EmailParserValidationError: Error, Equatable {
    case emptyBodyText
    case missingRequiredConfirmationField
    case unsupportedConfirmationKind
    case proposalNotFound
    case proposalNotPending
}

public struct EmailMessageContent: Equatable, Sendable {
    public var bodyText: String

    public init(bodyText: String) throws {
        guard !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EmailParserValidationError.emptyBodyText
        }

        self.bodyText = bodyText
    }
}

public enum ReviewAttentionFlag: String, Codable, Equatable, Sendable {
    case lowConfidence
    case missingAmount
    case missingDate
    case missingPayee
    case duplicateCandidate
}

public struct ReviewQueueItem: Codable, Equatable, Identifiable, Sendable {
    public var proposal: ProposedFinancialRecord
    public var attentionFlags: [ReviewAttentionFlag]

    public var id: UUID {
        proposal.id
    }

    public init(proposal: ProposedFinancialRecord, attentionFlags: [ReviewAttentionFlag]) {
        self.proposal = proposal
        self.attentionFlags = attentionFlags
    }
}

public enum TrustedFinancialRecord: Equatable, Sendable {
    case income(Income)
    case bill(Bill)
    case expense(Expense)
}

public struct ProposedRecordConfirmationInput: Equatable, Sendable {
    public var name: String
    public var amount: Money
    public var date: Date
    public var categoryID: UUID?
    public var paymentState: PaymentState?
    public var billAmountType: BillAmountType?
    public var billSpendingTreatment: BillSpendingTreatment?

    public init(
        name: String,
        amount: Money,
        date: Date,
        categoryID: UUID? = nil,
        paymentState: PaymentState? = nil,
        billAmountType: BillAmountType? = nil,
        billSpendingTreatment: BillSpendingTreatment? = nil
    ) {
        self.name = name
        self.amount = amount
        self.date = date
        self.categoryID = categoryID
        self.paymentState = paymentState
        self.billAmountType = billAmountType
        self.billSpendingTreatment = billSpendingTreatment
    }
}

public struct ProposedRecordReviewQueue: Codable, Equatable, Sendable {
    public private(set) var items: [ReviewQueueItem]
    public private(set) var confirmedSourceFingerprints: Set<String>

    public init(
        items: [ReviewQueueItem] = [],
        confirmedSourceFingerprints: Set<String> = []
    ) {
        self.items = items
        self.confirmedSourceFingerprints = confirmedSourceFingerprints
    }

    public mutating func enqueue(_ proposal: ProposedFinancialRecord) throws -> ReviewQueueItem {
        var flags = Self.attentionFlags(for: proposal)
        if try ProposedRecordDuplicateDetector.containsDuplicate(
            of: proposal,
            in: items.map(\.proposal),
            confirmedSourceFingerprints: confirmedSourceFingerprints
        ) {
            flags.append(.duplicateCandidate)
        }

        let item = ReviewQueueItem(proposal: proposal, attentionFlags: flags)
        items.append(item)
        return item
    }

    @discardableResult
    public mutating func confirm(
        proposalID: UUID,
        input: ProposedRecordConfirmationInput,
        confirmedAt: Date = Date()
    ) throws -> TrustedFinancialRecord {
        let index = try pendingIndex(for: proposalID)
        let proposal = items[index].proposal
        let trustedRecord = try Self.trustedRecord(from: proposal, input: input)

        items[index].proposal.reviewState = .confirmed(on: confirmedAt)
        confirmedSourceFingerprints.insert(proposal.source.stableMessageFingerprint)

        return trustedRecord
    }

    public mutating func reject(proposalID: UUID, rejectedAt: Date = Date()) throws {
        let index = try pendingIndex(for: proposalID)
        items[index].proposal.reviewState = .rejected(on: rejectedAt)
    }

    public mutating func deferProposal(proposalID: UUID, until: Date?) throws {
        let index = try pendingIndex(for: proposalID)
        items[index].proposal.reviewState = .deferred(until: until)
    }

    public mutating func merge(proposalID: UUID, into targetID: UUID, mergedAt: Date = Date()) throws {
        let index = try pendingIndex(for: proposalID)
        items[index].proposal.reviewState = .merged(into: targetID, on: mergedAt)
    }

    public static func attentionFlags(for proposal: ProposedFinancialRecord) -> [ReviewAttentionFlag] {
        var flags: [ReviewAttentionFlag] = []
        if proposal.confidence.score < 0.7 {
            flags.append(.lowConfidence)
        }
        if proposal.amount == nil {
            flags.append(.missingAmount)
        }
        if proposal.occurredAt == nil && proposal.dueDate == nil {
            flags.append(.missingDate)
        }
        if proposal.merchantOrPayee?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            flags.append(.missingPayee)
        }
        return flags
    }

    private func pendingIndex(for proposalID: UUID) throws -> Int {
        guard let index = items.firstIndex(where: { $0.id == proposalID }) else {
            throw EmailParserValidationError.proposalNotFound
        }
        guard items[index].proposal.reviewState == .pending else {
            throw EmailParserValidationError.proposalNotPending
        }
        return index
    }

    private static func trustedRecord(
        from proposal: ProposedFinancialRecord,
        input: ProposedRecordConfirmationInput
    ) throws -> TrustedFinancialRecord {
        switch proposal.kind {
        case .income:
            return .income(try Income(
                name: input.name,
                amount: input.amount,
                receivedDate: input.date,
                categoryID: input.categoryID
            ))
        case .bill:
            return .bill(try Bill(
                name: input.name,
                amount: input.amount,
                amountType: input.billAmountType ?? proposal.billAmountType ?? .fixed,
                spendingTreatment: input.billSpendingTreatment ?? proposal.billSpendingTreatment ?? .countsAsBill,
                dueDate: input.date,
                paymentState: input.paymentState ?? proposal.paymentState ?? .unpaid,
                categoryID: input.categoryID
            ))
        case .expense:
            guard let categoryID = input.categoryID else {
                throw EmailParserValidationError.missingRequiredConfirmationField
            }
            return .expense(try Expense(
                name: input.name,
                amount: input.amount,
                spentAt: input.date,
                categoryID: categoryID
            ))
        case .payment, .refund:
            throw EmailParserValidationError.unsupportedConfirmationKind
        }
    }
}

public enum DeterministicEmailParser {
    public static let parserIdentifier = "deterministic-email-parser-v1"

    public static func parse(
        candidate: FinanceEmailCandidate,
        content: EmailMessageContent,
        now: Date = Date()
    ) throws -> ProposedFinancialRecord {
        let combinedText = [
            candidate.sender,
            candidate.subject,
            candidate.snippet ?? "",
            content.bodyText
        ].joined(separator: "\n")
        let lowercased = combinedText.lowercased()

        let kind = recordKind(for: lowercased)
        let amount = extractAmount(from: combinedText)
        let parsedDate = extractISODate(from: combinedText)
        let payee = extractPayee(from: candidate, text: combinedText)
        let isCreditCardStatement = isCreditCardStatement(text: lowercased)
        let confidence = try confidence(
            kind: kind,
            amount: amount,
            date: parsedDate,
            payee: payee,
            text: lowercased,
            isCreditCardStatement: isCreditCardStatement
        )

        return try ProposedFinancialRecord(
            kind: kind,
            source: candidate.source,
            parserIdentifier: parserIdentifier,
            amount: amount,
            occurredAt: kind == .bill ? nil : parsedDate ?? candidate.receivedAt,
            dueDate: kind == .bill ? parsedDate : nil,
            merchantOrPayee: payee,
            categoryHint: categoryHint(for: kind, text: lowercased),
            paymentState: kind == .bill ? .unpaid : nil,
            billAmountType: kind == .bill && isCreditCardStatement ? .variableEstimate : nil,
            billSpendingTreatment: kind == .bill && isCreditCardStatement ? .expensesTrackedSeparately : nil,
            confidence: confidence,
            createdAt: now
        )
    }

    private static func recordKind(for text: String) -> ProposedRecordKind {
        if containsAny(["refund", "refunded", "credit issued"], in: text) {
            return .refund
        }
        if containsAny(["paycheck", "payroll", "direct deposit", "salary deposited"], in: text) {
            return .income
        }
        if containsAny(["receipt", "order total", "grand total", "total paid", "purchase date"], in: text) {
            return .expense
        }
        if containsAny(["bill due", "due date", "invoice", "statement balance"], in: text) {
            return .bill
        }
        if containsAny(["payment received", "payment confirmation", "paid successfully", "payment may be pending", "pending payment"], in: text) {
            return .payment
        }
        return .expense
    }

    private static func extractAmount(from text: String) -> Money? {
        let amount = #"([0-9]+(?:,[0-9]{3})*(?:\.[0-9]{2})?)"#
        let prioritizedPatterns = [
            #"(?i)(?:grand\s+total|order\s+total|total\s+(?:amount|paid|charged|due)|amount\s+due|\btotal\b)[^₱$0-9]{0,40}(?:PHP|USD|₱|\$)\s*\#(amount)"#,
            #"(?i)(?:grand\s+total|order\s+total|total\s+(?:amount|paid|charged|due)|amount\s+due|\btotal\b)[^0-9]{0,40}\#(amount)\s*(?:PHP|USD)"#,
            #"(?i)(?:charged|paid|payment|deposit|balance|refund|amount)[^₱$0-9]{0,40}(?:PHP|USD|₱|\$)\s*\#(amount)"#,
            #"(?i)(?:PHP|USD|₱|\$)\s*\#(amount)"#
        ]
        guard let match = prioritizedPatterns.compactMap({ firstMatch(pattern: $0, in: text) }).first,
              let rawValue = match.dropFirst().first(where: { !$0.isEmpty }) else {
            return nil
        }

        let value = rawValue.replacingOccurrences(of: ",", with: "")
        guard let decimal = Decimal(string: value), decimal > 0 else {
            return nil
        }

        return Money(amount: decimal, currencyCode: inferredCurrencyCode(from: match[0]))
    }

    private static func extractISODate(from text: String) -> Date? {
        let pattern = #"([0-9]{4}-[0-9]{2}-[0-9]{2})"#
        guard let match = firstMatch(pattern: pattern, in: text),
              let date = ISO8601DateFormatter().date(from: "\(match[1])T00:00:00Z") else {
            return nil
        }
        return date
    }

    private static func extractPayee(from candidate: FinanceEmailCandidate, text: String) -> String? {
        let labeledPattern = #"(?:merchant|payee|biller|from|store):\s*([^\n]+)"#
        if let match = firstMatch(pattern: labeledPattern, in: text) {
            return cleanPayee(match[1])
        }

        let senderName = candidate.sender.split(separator: "@").first.map(String.init)
        return senderName.flatMap(cleanPayee)
    }

    private static func confidence(
        kind: ProposedRecordKind,
        amount: Money?,
        date: Date?,
        payee: String?,
        text: String,
        isCreditCardStatement: Bool = false
    ) throws -> ParserConfidence {
        var score = Decimal(0.25)
        var reasons = ["deterministic-parser"]

        if amount != nil {
            score += 0.25
            reasons.append("amount-pattern")
        } else {
            reasons.append("missing-amount")
        }

        if date != nil {
            score += 0.15
            reasons.append(kind == .bill ? "due-date-pattern" : "date-pattern")
        } else {
            reasons.append("missing-date")
        }

        if payee != nil {
            score += 0.15
            reasons.append("payee-evidence")
        } else {
            reasons.append("missing-payee")
        }

        if containsAny(["receipt", "invoice", "payment", "refund", "deposit", "payroll"], in: text) {
            score += 0.10
            reasons.append("finance-keyword")
        }

        if isCreditCardStatement {
            score += 0.10
            reasons.append("credit-card-statement")
        }

        return try ParserConfidence(score: min(score, 1), reasons: reasons)
    }

    private static func categoryHint(for kind: ProposedRecordKind, text: String) -> String? {
        switch kind {
        case .income:
            return "Income"
        case .bill:
            return "Bills"
        case .refund:
            return "Refunds"
        case .payment:
            return "Payments"
        case .expense:
            if containsAny(["grocery", "market", "supermarket"], in: text) {
                return "Groceries"
            }
            if containsAny(["subscription", "streaming"], in: text) {
                return "Subscriptions"
            }
            return "Shopping"
        }
    }

    private static func containsAny(_ needles: [String], in text: String) -> Bool {
        needles.contains { text.contains($0) }
    }

    private static func isCreditCardStatement(text: String) -> Bool {
        if containsAny(
            [
                "credit card",
                "card statement",
                "minimum payment",
                "minimum amount due",
                "available credit"
            ],
            in: text
        ) {
            return true
        }

        return text.contains("statement balance") &&
            containsAny(["card", "visa", "mastercard"], in: text)
    }

    private static func cleanPayee(_ value: String) -> String? {
        let withoutAddress = value.split(separator: "<", maxSplits: 1).first.map(String.init) ?? value
        let withoutParenthetical = withoutAddress.replacingOccurrences(
            of: #"\([^)]*\)"#,
            with: "",
            options: .regularExpression
        )
        let cleaned = withoutParenthetical
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func inferredCurrencyCode(from text: String) -> String {
        let lowercased = text.lowercased()
        if lowercased.contains("₱") || lowercased.contains("php") {
            return "PHP"
        }
        if lowercased.contains("$") || lowercased.contains("usd") {
            return "USD"
        }
        return SupportedCurrency.defaultHomeCurrency.rawValue
    }

    private static func firstMatch(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let result = regex.firstMatch(in: text, range: range) else {
            return nil
        }

        return (0..<result.numberOfRanges).map { index in
            let matchRange = result.range(at: index)
            guard let range = Range(matchRange, in: text) else {
                return ""
            }
            return String(text[range])
        }
    }
}
