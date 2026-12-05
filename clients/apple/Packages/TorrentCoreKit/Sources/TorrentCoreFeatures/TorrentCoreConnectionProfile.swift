import Foundation
import TorrentCoreAPI

public enum TorrentCoreConnectionProfileError: Error, Equatable, Sendable {
    case emptyName
    case invalidAddress
    case duplicateAddress
    case profileNotFound
}

extension TorrentCoreConnectionProfileError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .emptyName:
            "Enter a name for this TorrentCore installation."
        case .invalidAddress:
            "Enter an HTTP or HTTPS TorrentCore address containing only a host and optional port."
        case .duplicateAddress:
            "A connection profile already uses this TorrentCore address."
        case .profileNotFound:
            "The selected TorrentCore connection profile no longer exists."
        }
    }
}

public enum TorrentCoreConnectionEnvironment: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case unclassified
    case production
    case test

    public var id: Self { self }

    public var displayName: String {
        switch self {
        case .unclassified: "Unclassified"
        case .production: "Production"
        case .test: "Test"
        }
    }
}

public struct TorrentCoreConnectionProfile: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var baseURL: URL
    public var environment: TorrentCoreConnectionEnvironment
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        address: String,
        environment: TorrentCoreConnectionEnvironment = .unclassified,
        createdAt: Date = Date(),
        updatedAt: Date? = nil
    ) throws {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw TorrentCoreConnectionProfileError.emptyName
        }

        let normalizedURL: URL
        do {
            normalizedURL = try TorrentCoreClient.normalizedBaseURL(address)
        } catch {
            throw TorrentCoreConnectionProfileError.invalidAddress
        }

        self.id = id
        self.name = trimmedName
        self.baseURL = normalizedURL
        self.environment = environment
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case baseURL
        case environment
        case createdAt
        case updatedAt
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        baseURL = try container.decode(URL.self, forKey: .baseURL)
        environment = try container.decodeIfPresent(
            TorrentCoreConnectionEnvironment.self,
            forKey: .environment
        ) ?? .unclassified
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}

public enum TorrentCoreRefreshInterval: Int, CaseIterable, Codable, Hashable, Sendable {
    case fiveSeconds = 5
    case tenSeconds = 10
    case fifteenSeconds = 15

    public static let defaultValue = Self.fifteenSeconds

    public var seconds: TimeInterval {
        TimeInterval(rawValue)
    }
}

/// Operator text size for this Mac (UI-001 slice 3, Native UI Baseline: Text Size). `standard` is the macOS size for
/// every text style.
public enum TorrentCoreTextSize: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case smaller
    case standard
    case large
    case larger
    case largest

    public static let defaultValue = Self.standard

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smaller: "Smaller"
        case .standard: "Standard"
        case .large: "Large"
        case .larger: "Larger"
        case .largest: "Largest"
        }
    }

    /// Factor applied to the macOS size of each text style.
    public var scale: Double {
        switch self {
        case .smaller: 0.9
        case .standard: 1
        case .large: 1.15
        case .larger: 1.3
        case .largest: 1.5
        }
    }

    /// The next size up, or `nil` at the largest size.
    public var bigger: TorrentCoreTextSize? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self), index + 1 < all.count else { return nil }
        return all[index + 1]
    }

    /// The next size down, or `nil` at the smallest size.
    public var smaller: TorrentCoreTextSize? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self), index > 0 else { return nil }
        return all[index - 1]
    }
}

public struct TorrentCoreClientPreferences: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var profiles: [TorrentCoreConnectionProfile]
    public var activeProfileID: UUID?
    public var refreshInterval: TorrentCoreRefreshInterval
    public var autoRefreshEnabled: Bool

    public init(
        schemaVersion: Int = currentSchemaVersion,
        profiles: [TorrentCoreConnectionProfile] = [],
        activeProfileID: UUID? = nil,
        refreshInterval: TorrentCoreRefreshInterval = .defaultValue,
        autoRefreshEnabled: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.profiles = profiles
        self.activeProfileID = activeProfileID
        self.refreshInterval = refreshInterval
        self.autoRefreshEnabled = autoRefreshEnabled
    }

    public var activeProfile: TorrentCoreConnectionProfile? {
        guard let activeProfileID else {
            return nil
        }
        return profiles.first { $0.id == activeProfileID }
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case profiles
        case activeProfileID
        case refreshInterval
        case autoRefreshEnabled
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let storedVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        guard storedVersion == 1 || storedVersion == Self.currentSchemaVersion else {
            throw TorrentCoreProfileStoreError.unsupportedSchemaVersion(storedVersion)
        }

        schemaVersion = Self.currentSchemaVersion
        profiles = try container.decodeIfPresent(
            [TorrentCoreConnectionProfile].self,
            forKey: .profiles
        ) ?? []
        activeProfileID = try container.decodeIfPresent(UUID.self, forKey: .activeProfileID)
        refreshInterval = try container.decodeIfPresent(
            TorrentCoreRefreshInterval.self,
            forKey: .refreshInterval
        ) ?? .defaultValue
        autoRefreshEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoRefreshEnabled
        ) ?? true
    }
}
