import Foundation

public enum LaunchCrashReportingError: Error, Equatable {
    case unsupportedSignalKind(LaunchSignalKind)
    case rejectedByPrivacyReview
}

public protocol CrashReportingClient {
    func recordBreadcrumb(_ breadcrumb: CrashBreadcrumb) throws
    func setCustomKey(_ key: CrashCustomKey) throws
}

public struct CrashBreadcrumb: Codable, Equatable, Sendable {
    public var name: String
    public var metadata: [String: String]

    public init(name: String, metadata: [String: String] = [:]) {
        self.name = name
        self.metadata = metadata
    }
}

public struct CrashCustomKey: Codable, Equatable, Sendable {
    public var name: String
    public var value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

public struct LaunchSignalCrashReportingAdapter {
    public var client: CrashReportingClient

    public init(client: CrashReportingClient) {
        self.client = client
    }

    public func record(_ signal: LaunchSignal) throws {
        guard signal.kind == .crashBreadcrumb else {
            throw LaunchCrashReportingError.unsupportedSignalKind(signal.kind)
        }
        guard LaunchPrivacyReview.accepts(signal) else {
            throw LaunchCrashReportingError.rejectedByPrivacyReview
        }

        try client.recordBreadcrumb(CrashBreadcrumb(
            name: signal.name.rawValue,
            metadata: Self.properties(from: signal.fields)
        ))
    }

    public func setCustomKey(_ signal: LaunchSignal, field: LaunchSignalField) throws {
        guard signal.kind == .crashCustomKey else {
            throw LaunchCrashReportingError.unsupportedSignalKind(signal.kind)
        }
        guard LaunchPrivacyReview.accepts(signal) else {
            throw LaunchCrashReportingError.rejectedByPrivacyReview
        }
        guard let value = signal.fields[field] else {
            throw LaunchPrivacyValidationError.disallowedField(field.rawValue)
        }

        try client.setCustomKey(CrashCustomKey(
            name: field.rawValue,
            value: Self.stringValue(for: value)
        ))
    }

    private static func properties(from fields: [LaunchSignalField: LaunchSignalValue]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: fields.map { field, value in
            (field.rawValue, stringValue(for: value))
        })
    }

    private static func stringValue(for value: LaunchSignalValue) -> String {
        switch value {
        case let .label(label):
            return label.rawValue
        case let .flag(flag):
            return flag ? "true" : "false"
        case let .countBucket(bucket):
            return bucket.rawValue
        case let .durationBucket(bucket):
            return bucket.rawValue
        }
    }
}
