import Foundation

public enum LaunchReadinessValidationError: Error, Equatable {
    case missingPrimaryDevice
    case incompleteRequiredCheck(String)
}

public enum LaunchDevicePriority: String, Codable, Equatable, Sendable {
    case primary
    case secondary
}

public struct LaunchDeviceProfile: Codable, Equatable, Hashable, Sendable {
    public var modelName: String
    public var priority: LaunchDevicePriority

    public init(modelName: String, priority: LaunchDevicePriority) {
        self.modelName = modelName
        self.priority = priority
    }

    public static let iPhone12Pro = LaunchDeviceProfile(
        modelName: "iPhone 12 Pro",
        priority: .primary
    )
}

public enum LaunchReadinessCheckKind: String, Codable, Equatable, Sendable {
    case betaWorkflow
    case accessibility
    case privacy
    case support
    case launchQA
}

public struct LaunchReadinessCheck: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: LaunchReadinessCheckKind
    public var title: String
    public var isRequired: Bool
    public var isComplete: Bool
    public var coveredDevices: [LaunchDeviceProfile]

    public init(
        id: String,
        kind: LaunchReadinessCheckKind,
        title: String,
        isRequired: Bool = true,
        isComplete: Bool = false,
        coveredDevices: [LaunchDeviceProfile] = []
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.isRequired = isRequired
        self.isComplete = isComplete
        self.coveredDevices = coveredDevices
    }
}

public struct LaunchReadinessGate: Codable, Equatable, Sendable {
    public var primaryDevice: LaunchDeviceProfile
    public var checks: [LaunchReadinessCheck]

    public init(
        primaryDevice: LaunchDeviceProfile = .iPhone12Pro,
        checks: [LaunchReadinessCheck]
    ) {
        self.primaryDevice = primaryDevice
        self.checks = checks
    }

    public func validateForExternalBeta() throws {
        for check in checks where check.isRequired {
            guard check.isComplete else {
                throw LaunchReadinessValidationError.incompleteRequiredCheck(check.id)
            }
            guard check.coveredDevices.contains(primaryDevice) else {
                throw LaunchReadinessValidationError.missingPrimaryDevice
            }
        }
    }
}
