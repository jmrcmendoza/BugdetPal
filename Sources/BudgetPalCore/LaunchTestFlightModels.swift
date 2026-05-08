import Foundation

public enum TestFlightReadinessError: Error, Equatable {
    case emptyVersion
    case emptyBuildNumber
    case emptyReleaseNotes
    case unsafeReleaseNotes
    case betaGateFailed
}

public struct TestFlightBuildCandidate: Codable, Equatable, Sendable {
    public var version: String
    public var buildNumber: String
    public var releaseNotes: LaunchPrivacySafeLabel
    public var readinessGate: LaunchReadinessGate

    public init(
        version: String,
        buildNumber: String,
        releaseNotes: LaunchPrivacySafeLabel,
        readinessGate: LaunchReadinessGate
    ) throws {
        guard !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TestFlightReadinessError.emptyVersion
        }
        guard !buildNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TestFlightReadinessError.emptyBuildNumber
        }

        self.version = version
        self.buildNumber = buildNumber
        self.releaseNotes = releaseNotes
        self.readinessGate = readinessGate
    }

    public func validateForInternalTesting() throws {
        do {
            try readinessGate.validateForExternalBeta()
        } catch {
            throw TestFlightReadinessError.betaGateFailed
        }
    }
}
