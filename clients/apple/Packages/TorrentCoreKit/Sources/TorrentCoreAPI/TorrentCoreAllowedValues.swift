import Foundation

/// The lists of allowed values the Service sends (UI-001 A-01), so Native keeps no copies of its own.
public struct TorrentCoreAllowedValues: Codable, Hashable, Sendable {
    /// A setting value as the Service stores it, with the label the operator sees.
    public struct Choice: Codable, Hashable, Identifiable, Sendable {
        public let value: String
        public let label: String
        public var id: String { value }

        public init(value: String, label: String) {
            self.value = value
            self.label = label
        }
    }

    /// A log level: the value the Logs query takes and the name the operator sees.
    public struct LogLevel: Codable, Hashable, Identifiable, Sendable {
        public let level: TorrentCoreActivityLogLevel
        public let name: String
        public var id: Int32 { level.rawValue }

        public init(level: TorrentCoreActivityLogLevel, name: String) {
            self.level = level
            self.name = name
        }
    }

    public let torrentStates: [String]
    public let logLevels: [LogLevel]
    public let historyOutcomes: [String]
    public let seedingStopModes: [Choice]
    public let completedTorrentCleanupModes: [Choice]
    public let engineEncryptionModes: [Choice]
    public let vpnRecoveryModes: [Choice]

    public init(
        torrentStates: [String],
        logLevels: [LogLevel],
        historyOutcomes: [String],
        seedingStopModes: [Choice],
        completedTorrentCleanupModes: [Choice],
        engineEncryptionModes: [Choice],
        vpnRecoveryModes: [Choice]
    ) {
        self.torrentStates = torrentStates
        self.logLevels = logLevels
        self.historyOutcomes = historyOutcomes
        self.seedingStopModes = seedingStopModes
        self.completedTorrentCleanupModes = completedTorrentCleanupModes
        self.engineEncryptionModes = engineEncryptionModes
        self.vpnRecoveryModes = vpnRecoveryModes
    }
}

extension TorrentCoreAllowedValues {
    init(_ value: Components.Schemas.AllowedValuesDto) {
        self.init(
            torrentStates: value.torrentStates ?? [],
            logLevels: (value.logLevels ?? []).compactMap {
                guard let name = $0.name, !name.isEmpty else { return nil }
                return LogLevel(level: TorrentCoreActivityLogLevel(rawValue: $0.value), name: name)
            },
            historyOutcomes: value.historyOutcomes ?? [],
            seedingStopModes: Self.choices(value.seedingStopModes),
            completedTorrentCleanupModes: Self.choices(value.completedTorrentCleanupModes),
            engineEncryptionModes: Self.choices(value.engineEncryptionModes),
            vpnRecoveryModes: Self.choices(value.vpnRecoveryModes)
        )
    }

    private static func choices(_ values: [Components.Schemas.AllowedValueChoiceDto]?) -> [Choice] {
        (values ?? []).compactMap {
            guard let value = $0.value, !value.isEmpty else { return nil }
            return Choice(value: value, label: $0.label ?? value)
        }
    }
}
