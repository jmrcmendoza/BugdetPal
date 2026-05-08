import Foundation

public enum LaunchAnalyticsError: Error, Equatable {
    case unsupportedSignalKind(LaunchSignalKind)
    case rejectedByPrivacyReview
}

public protocol AnalyticsClient {
    func track(_ event: AnalyticsEvent) throws
}

public struct AnalyticsEvent: Codable, Equatable, Sendable {
    public var name: String
    public var properties: [String: String]

    public init(name: String, properties: [String: String] = [:]) {
        self.name = name
        self.properties = properties
    }
}

public struct LaunchSignalAnalyticsAdapter {
    public var client: AnalyticsClient

    public init(client: AnalyticsClient) {
        self.client = client
    }

    public func track(_ signal: LaunchSignal) throws {
        guard signal.kind == .analyticsEvent else {
            throw LaunchAnalyticsError.unsupportedSignalKind(signal.kind)
        }
        guard LaunchPrivacyReview.accepts(signal) else {
            throw LaunchAnalyticsError.rejectedByPrivacyReview
        }

        try client.track(AnalyticsEvent(
            name: signal.name.rawValue,
            properties: Self.properties(from: signal.fields)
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
