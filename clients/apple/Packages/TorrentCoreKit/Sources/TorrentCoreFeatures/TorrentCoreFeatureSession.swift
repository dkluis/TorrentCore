import Foundation
import Observation
import TorrentCoreAPI

public enum TorrentCoreFeatureContext: Equatable, Sendable {
    case none
    case connection
    case dashboard
    case torrents
    case torrentDetail(UUID)
    case torrentListAndDetail(UUID)
    case addMagnet
    case history(query: TorrentCoreHistoryQuery, selectedTorrentID: UUID?)
    case logs(TorrentCoreLogQuery)
    case peers(UUID)
    case trackers(UUID)
    case serviceSettings

    var refreshesPeriodically: Bool {
        switch self {
        case .dashboard, .torrents, .torrentDetail, .torrentListAndDetail,
             .history, .logs, .peers, .trackers:
            true
        case .none, .connection, .addMagnet, .serviceSettings:
            false
        }
    }
}

public enum TorrentCoreConnectionState: Equatable, Sendable {
    case noProfile
    case notConnected(profileID: UUID)
    case connecting(profileID: UUID)
    case connected(profileID: UUID, connectedAt: Date)
    case offline(profileID: UUID, attemptedAt: Date, message: String)

    public var isConnected: Bool {
        if case .connected = self {
            return true
        }
        return false
    }
}

public enum TorrentCoreFeaturePhase: Equatable, Sendable {
    case idle
    case loading
    case current
    case stale(message: String)
}

public struct TorrentCoreFeatureSnapshot<Value: Sendable>: Sendable {
    public private(set) var value: Value?
    public private(set) var phase: TorrentCoreFeaturePhase
    public private(set) var lastSuccessfulAt: Date?

    public init(
        value: Value? = nil,
        phase: TorrentCoreFeaturePhase = .idle,
        lastSuccessfulAt: Date? = nil
    ) {
        self.value = value
        self.phase = phase
        self.lastSuccessfulAt = lastSuccessfulAt
    }

    mutating func beginLoading() {
        phase = .loading
    }

    mutating func succeed(_ value: Value, at date: Date) {
        self.value = value
        phase = .current
        lastSuccessfulAt = date
    }

    mutating func fail(message: String) {
        phase = .stale(message: message)
    }

    mutating func reset() {
        self = .init()
    }
}

/// The torrent actions in the Torrents overlay (UI-001 slice 9, TUI-016).
public enum TorrentCoreTorrentAction: CaseIterable, Sendable {
    case pause
    case resume
    case makeNext
    case hold
    case releaseHold
    case resumeNext
    case resumeOnHold
    case refreshMetadata
    case resetMetadataSession
    case retryCompletionCallback
    case remove
}

extension TorrentCoreActionReasons {
    /// The Service's reason that `action` is unavailable for the torrent's state.
    public func reason(for action: TorrentCoreTorrentAction) -> String? {
        switch action {
        case .pause: pause
        case .resume: resume
        case .makeNext: makeNext
        case .hold: hold
        case .releaseHold: releaseHold
        case .resumeNext: resumeNext
        case .resumeOnHold: resumeOnHold
        case .refreshMetadata: refreshMetadata
        case .resetMetadataSession: resetMetadataSession
        case .retryCompletionCallback: retryCompletionCallback
        case .remove: remove
        }
    }
}

public enum TorrentCoreFeatureActionError: Error, Equatable, Sendable {
    case offline
    case capabilityUnavailable
    case actionAlreadyInProgress
}

extension TorrentCoreFeatureActionError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .offline:
            "Refresh the TorrentCore connection before performing this action."
        case .capabilityUnavailable:
            "TorrentCore does not currently allow this action."
        case .actionAlreadyInProgress:
            "Wait for the current TorrentCore action to finish."
        }
    }
}

@MainActor
@Observable
public final class TorrentCoreFeatureSession {
    public private(set) var preferences = TorrentCoreClientPreferences()
    public private(set) var connectionState: TorrentCoreConnectionState = .noProfile
    public private(set) var health: TorrentCoreServiceHealth?
    public private(set) var hostStatus = TorrentCoreFeatureSnapshot<TorrentCoreHostStatus>()
    public private(set) var torrents = TorrentCoreFeatureSnapshot<[TorrentCoreTorrentSummary]>()
    public private(set) var torrentDetail = TorrentCoreFeatureSnapshot<TorrentCoreTorrentDetail>()
    public private(set) var categories = TorrentCoreFeatureSnapshot<[TorrentCoreCategory]>()
    public private(set) var history = TorrentCoreFeatureSnapshot<[TorrentCoreHistorySummary]>()
    public private(set) var historyFilterOptions =
        TorrentCoreFeatureSnapshot<TorrentCoreHistoryFilterOptions>()
    public private(set) var historyDetail = TorrentCoreFeatureSnapshot<TorrentCoreHistoryDetail>()
    public private(set) var abandonedHistory = TorrentCoreFeatureSnapshot<[TorrentCoreHistorySummary]>()
    public private(set) var logs = TorrentCoreFeatureSnapshot<[TorrentCoreActivityLogEntry]>()
    public private(set) var activityLogFilterOptions =
        TorrentCoreFeatureSnapshot<TorrentCoreActivityLogFilterOptions>()
    /// The Dashboard's slow-operation graph; loaded only on request, never by the periodic refresh (UI-001 slice 12).
    public private(set) var slowOperations = TorrentCoreFeatureSnapshot<TorrentCoreSlowOperationTimeline>()
    public private(set) var peers = TorrentCoreFeatureSnapshot<[TorrentCorePeer]>()
    public private(set) var trackers = TorrentCoreFeatureSnapshot<[TorrentCoreTracker]>()
    public private(set) var runtimeSettings = TorrentCoreFeatureSnapshot<TorrentCoreRuntimeSettings>()
    /// The Service's lists of allowed values (UI-001 A-01), loaded once per connection. Native offers no built-in
    /// lists instead; on failure the snapshot keeps the error, and the views say so.
    public private(set) var allowedValues = TorrentCoreFeatureSnapshot<TorrentCoreAllowedValues>()
    /// Set when the Service restarts, so its lists are loaded again in the same refresh (UI-001 slice 8).
    private var allowedValuesNeedReload = false
    public private(set) var activeMutation: TorrentCoreOperation?
    public private(set) var context: TorrentCoreFeatureContext = .none

    public var activeProfile: TorrentCoreConnectionProfile? {
        preferences.activeProfile
    }

    @ObservationIgnored private let profileStore: any TorrentCoreProfilePersisting
    @ObservationIgnored private let clientFactory: any TorrentCoreServiceClientBuilding
    @ObservationIgnored private let sleeper: any TorrentCoreSleeping
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let restartRecoveryDelay: TimeInterval
    @ObservationIgnored private var client: (any TorrentCoreServiceClientProtocol)?
    @ObservationIgnored private var clientProfileID: UUID?
    @ObservationIgnored private var generation = 0

    public init(
        profileStore: any TorrentCoreProfilePersisting = UserDefaultsTorrentCoreProfileStore(),
        clientFactory: any TorrentCoreServiceClientBuilding = LiveTorrentCoreServiceClientFactory(),
        sleeper: any TorrentCoreSleeping = ContinuousTorrentCoreSleeper(),
        now: @escaping @Sendable () -> Date = { Date() },
        restartRecoveryDelay: TimeInterval = 2
    ) {
        self.profileStore = profileStore
        self.clientFactory = clientFactory
        self.sleeper = sleeper
        self.now = now
        self.restartRecoveryDelay = restartRecoveryDelay
    }

    public func load() async throws {
        let loadedPreferences = try await profileStore.load()
        preferences = loadedPreferences
        resetRemoteState()
    }

    @discardableResult
    public func addProfile(
        name: String,
        address: String,
        environment: TorrentCoreConnectionEnvironment = .unclassified,
        makeActive: Bool = true
    ) async throws -> TorrentCoreConnectionProfile {
        let profile = try TorrentCoreConnectionProfile(
            name: name,
            address: address,
            environment: environment,
            createdAt: now()
        )
        try ensureUniqueAddress(profile.baseURL, excluding: nil)

        var updatedPreferences = preferences
        updatedPreferences.profiles.append(profile)
        updatedPreferences.profiles.sort {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        if makeActive {
            updatedPreferences.activeProfileID = profile.id
        }
        try await profileStore.save(updatedPreferences)

        let profileChanged = preferences.activeProfileID != updatedPreferences.activeProfileID
        preferences = updatedPreferences
        if profileChanged {
            resetRemoteState()
        }
        return profile
    }

    @discardableResult
    public func updateProfile(
        id: UUID,
        name: String,
        address: String,
        environment: TorrentCoreConnectionEnvironment? = nil
    ) async throws -> TorrentCoreConnectionProfile {
        guard let index = preferences.profiles.firstIndex(where: { $0.id == id }) else {
            throw TorrentCoreConnectionProfileError.profileNotFound
        }

        let existing = preferences.profiles[index]
        let updatedProfile = try TorrentCoreConnectionProfile(
            id: existing.id,
            name: name,
            address: address,
            environment: environment ?? existing.environment,
            createdAt: existing.createdAt,
            updatedAt: now()
        )
        try ensureUniqueAddress(updatedProfile.baseURL, excluding: id)

        var updatedPreferences = preferences
        updatedPreferences.profiles[index] = updatedProfile
        updatedPreferences.profiles.sort {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        try await profileStore.save(updatedPreferences)
        preferences = updatedPreferences

        if preferences.activeProfileID == id {
            resetRemoteState()
        }
        return updatedProfile
    }

    public func removeProfile(id: UUID) async throws {
        guard preferences.profiles.contains(where: { $0.id == id }) else {
            throw TorrentCoreConnectionProfileError.profileNotFound
        }

        var updatedPreferences = preferences
        updatedPreferences.profiles.removeAll { $0.id == id }
        if updatedPreferences.activeProfileID == id {
            updatedPreferences.activeProfileID = nil
        }
        try await profileStore.save(updatedPreferences)

        let removedActiveProfile = preferences.activeProfileID == id
        preferences = updatedPreferences
        if removedActiveProfile {
            resetRemoteState()
        }
    }

    public func selectProfile(id: UUID?) async throws {
        if let id, !preferences.profiles.contains(where: { $0.id == id }) {
            throw TorrentCoreConnectionProfileError.profileNotFound
        }
        guard preferences.activeProfileID != id else {
            return
        }

        var updatedPreferences = preferences
        updatedPreferences.activeProfileID = id
        try await profileStore.save(updatedPreferences)
        preferences = updatedPreferences
        resetRemoteState()
    }

    public func setRefreshInterval(_ interval: TorrentCoreRefreshInterval) async throws {
        guard preferences.refreshInterval != interval else {
            return
        }

        var updatedPreferences = preferences
        updatedPreferences.refreshInterval = interval
        try await profileStore.save(updatedPreferences)
        preferences = updatedPreferences
    }

    public func setAutoRefreshEnabled(_ isEnabled: Bool) async throws {
        guard preferences.autoRefreshEnabled != isEnabled else {
            return
        }

        var updatedPreferences = preferences
        updatedPreferences.autoRefreshEnabled = isEnabled
        try await profileStore.save(updatedPreferences)
        preferences = updatedPreferences
    }

    /// Checks the Service at `address` as connecting does, and returns its host status so Connection can name the
    /// Service version and build it reached (UI-001 slice 10, TUI-042).
    public func testConnection(address: String) async throws -> TorrentCoreHostStatus {
        let profile = try TorrentCoreConnectionProfile(name: "Connection Test", address: address)
        let testClient = try clientFactory.makeClient(baseURL: profile.baseURL)
        _ = try await testClient.probe()
        return try await testClient.hostStatus()
    }

    public func setContext(_ context: TorrentCoreFeatureContext) {
        guard self.context != context else {
            return
        }
        self.context = context
        generation += 1
    }

    public func refresh() async {
        let requestedContext = context
        guard requestedContext != .none else {
            return
        }
        await refresh(requestedContext, expectedGeneration: generation)
    }

    public func refresh(_ requestedContext: TorrentCoreFeatureContext) async {
        await refresh(requestedContext, expectedGeneration: nil)
    }

    /// Loads the lists of allowed values for the active connection (UI-001 A-01).
    public func refreshHistoryFilterOptions() async {
        guard let requestedProfile = activeProfile else {
            return
        }
        let requestedGeneration = generation
        historyFilterOptions.beginLoading()
        do {
            let serviceClient = try serviceClient(for: requestedProfile)
            let options = try await serviceClient.historyFilterOptions()
            guard activeProfile?.id == requestedProfile.id,
                  generation == requestedGeneration,
                  !Task.isCancelled
            else {
                return
            }
            historyFilterOptions.succeed(options, at: now())
        } catch {
            guard activeProfile?.id == requestedProfile.id,
                  generation == requestedGeneration,
                  !(error is CancellationError)
            else {
                return
            }
            historyFilterOptions.fail(message: errorMessage(error))
        }
    }

    public func refreshActivityLogFilterOptions() async {
        guard let requestedProfile = activeProfile else {
            return
        }
        let requestedGeneration = generation
        activityLogFilterOptions.beginLoading()
        do {
            let serviceClient = try serviceClient(for: requestedProfile)
            let options = try await serviceClient.activityLogFilterOptions()
            guard activeProfile?.id == requestedProfile.id,
                  generation == requestedGeneration,
                  !Task.isCancelled
            else {
                return
            }
            activityLogFilterOptions.succeed(options, at: now())
        } catch {
            guard activeProfile?.id == requestedProfile.id,
                  generation == requestedGeneration,
                  !(error is CancellationError)
            else {
                return
            }
            activityLogFilterOptions.fail(message: errorMessage(error))
        }
    }

    /// Loads every `runtime.operation.slow` log entry between the bounds (either may be `nil` for no bound) for the
    /// Dashboard graph (UI-001 slice 12).
    public func refreshSlowOperations(fromUTC: Date?, toUTC: Date?) async {
        guard let requestedProfile = activeProfile else {
            return
        }
        let requestedGeneration = generation
        slowOperations.beginLoading()
        do {
            let serviceClient = try serviceClient(for: requestedProfile)
            let entries = try await serviceClient.logs(query: TorrentCoreLogQuery(
                take: TorrentCoreLogQuery.allRows,
                eventType: TorrentCoreSlowOperationTimeline.eventType,
                fromUTC: fromUTC,
                toUTC: toUTC
            ))
            guard activeProfile?.id == requestedProfile.id,
                  generation == requestedGeneration,
                  !Task.isCancelled
            else {
                return
            }
            slowOperations.succeed(TorrentCoreSlowOperationTimeline(entries: entries), at: now())
        } catch {
            guard activeProfile?.id == requestedProfile.id,
                  generation == requestedGeneration,
                  !(error is CancellationError)
            else {
                return
            }
            slowOperations.fail(message: errorMessage(error))
        }
    }

    public func refreshWhileVisible(_ requestedContext: TorrentCoreFeatureContext) async {
        await refresh(requestedContext)
        guard preferences.autoRefreshEnabled, requestedContext.refreshesPeriodically else {
            return
        }

        let interval = preferences.refreshInterval.seconds
        while !Task.isCancelled {
            do {
                try await sleeper.sleep(for: interval)
            } catch {
                return
            }
            guard !Task.isCancelled else {
                return
            }
            await refresh(requestedContext)
        }
    }

    public func canAddMagnet() -> Bool {
        connectionState.isConnected && hostStatus.value?.supportsMagnetAdds == true
    }

    public func canPause(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected
            && hostStatus.value?.supportsPause == true
            && torrent.canPause
    }

    public func canResume(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected
            && hostStatus.value?.supportsResume == true
            && torrent.canResume
    }

    public func canMakeNext(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.canMakeNext
    }

    public func canHold(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.canHold
    }

    public func canReleaseHold(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.canReleaseHold
    }

    public func canResumeNext(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.canResumeNext
    }

    public func canResumeOnHold(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.canResumeOnHold
    }

    public func canRemove(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected
            && hostStatus.value?.supportsRemove == true
            && torrent.canRemove
    }

    public func canRefreshMetadata(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.canRefreshMetadata
    }

    public func canResetMetadataSession(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.torrentID != nil && torrent.canResetMetadataSession
    }

    public func canRetryCompletionCallback(_ torrent: TorrentCoreTorrentSummary) -> Bool {
        connectionState.isConnected && torrent.canRetryCompletionCallback
    }

    /// Whether `action` can run now for `torrent`: connected, no other action running, the Service offers it, and
    /// the torrent's state allows it.
    public func isActionAvailable(
        _ action: TorrentCoreTorrentAction,
        for torrent: TorrentCoreTorrentSummary,
        isActing: Bool
    ) -> Bool {
        !isActing && hostOffers(action) && Self.torrentAllows(action, torrent) && connectionState.isConnected
    }

    /// Why `action` is unavailable for `torrent`, shown as the greyed button's hover note (UI-001 slice 9, B-18;
    /// wording agreed 2026-12-07): the first that applies of not connected, another action still running, the
    /// Service not offering the action, and the Service's own reason for the torrent's state (slice 8, A-02).
    /// Nil when the action is available.
    public func unavailableReason(
        _ action: TorrentCoreTorrentAction,
        for torrent: TorrentCoreTorrentSummary,
        isActing: Bool
    ) -> String? {
        guard connectionState.isConnected else {
            return TorrentCoreFeatureActionError.offline.errorDescription
        }
        if isActing {
            return TorrentCoreFeatureActionError.actionAlreadyInProgress.errorDescription
        }
        guard hostOffers(action) else {
            return TorrentCoreFeatureActionError.capabilityUnavailable.errorDescription
        }
        guard !Self.torrentAllows(action, torrent) else {
            return nil
        }
        return torrent.actionReasons.reason(for: action)
    }

    private func hostOffers(_ action: TorrentCoreTorrentAction) -> Bool {
        switch action {
        case .pause: hostStatus.value?.supportsPause == true
        case .resume: hostStatus.value?.supportsResume == true
        case .remove: hostStatus.value?.supportsRemove == true
        case .makeNext, .hold, .releaseHold, .resumeNext, .resumeOnHold, .refreshMetadata, .resetMetadataSession,
             .retryCompletionCallback: true
        }
    }

    private static func torrentAllows(_ action: TorrentCoreTorrentAction, _ torrent: TorrentCoreTorrentSummary) -> Bool {
        switch action {
        case .pause: torrent.canPause
        case .resume: torrent.canResume
        case .makeNext: torrent.canMakeNext
        case .hold: torrent.canHold
        case .releaseHold: torrent.canReleaseHold
        case .resumeNext: torrent.canResumeNext
        case .resumeOnHold: torrent.canResumeOnHold
        case .refreshMetadata: torrent.canRefreshMetadata
        case .resetMetadataSession: torrent.torrentID != nil && torrent.canResetMetadataSession
        case .retryCompletionCallback: torrent.canRetryCompletionCallback
        case .remove: torrent.canRemove
        }
    }

    public func addMagnet(
        _ magnetURI: String,
        categoryKey: String? = nil
    ) async throws -> TorrentCoreTorrentDetail {
        guard canAddMagnet() else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        let serviceClient = try beginMutation(.addMagnet)
        do {
            let result = try await serviceClient.addMagnet(magnetURI, categoryKey: categoryKey)
            activeMutation = nil
            torrentDetail.succeed(result, at: now())
            await refresh()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func pause(_ torrent: TorrentCoreTorrentSummary) async throws -> TorrentCoreActionResult {
        guard canPause(torrent), let torrentID = torrent.torrentID else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        let serviceClient = try beginMutation(.pause)
        do {
            let result = try await serviceClient.pause(id: torrentID)
            activeMutation = nil
            await refresh()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func resume(_ torrent: TorrentCoreTorrentSummary) async throws -> TorrentCoreActionResult {
        guard canResume(torrent), let torrentID = torrent.torrentID else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        let serviceClient = try beginMutation(.resume)
        do {
            let result = try await serviceClient.resume(id: torrentID)
            activeMutation = nil
            await refresh()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func makeNext(_ torrent: TorrentCoreTorrentSummary) async throws -> TorrentCoreActionResult {
        try await performQueueAction(torrent, operation: .makeNext, allowed: canMakeNext(torrent)) {
            try await $0.makeNext(id: $1)
        }
    }

    public func hold(_ torrent: TorrentCoreTorrentSummary) async throws -> TorrentCoreActionResult {
        try await performQueueAction(torrent, operation: .hold, allowed: canHold(torrent)) {
            try await $0.hold(id: $1)
        }
    }

    public func releaseHold(_ torrent: TorrentCoreTorrentSummary) async throws -> TorrentCoreActionResult {
        try await performQueueAction(torrent, operation: .releaseHold, allowed: canReleaseHold(torrent)) {
            try await $0.releaseHold(id: $1)
        }
    }

    public func resumeNext(_ torrent: TorrentCoreTorrentSummary) async throws -> TorrentCoreActionResult {
        try await performQueueAction(torrent, operation: .resumeNext, allowed: canResumeNext(torrent)) {
            try await $0.resumeNext(id: $1)
        }
    }

    public func resumeOnHold(_ torrent: TorrentCoreTorrentSummary) async throws -> TorrentCoreActionResult {
        try await performQueueAction(torrent, operation: .resumeOnHold, allowed: canResumeOnHold(torrent)) {
            try await $0.resumeOnHold(id: $1)
        }
    }

    private func performQueueAction(
        _ torrent: TorrentCoreTorrentSummary,
        operation: TorrentCoreOperation,
        allowed: Bool,
        action: (any TorrentCoreServiceClientProtocol, UUID) async throws -> TorrentCoreActionResult
    ) async throws -> TorrentCoreActionResult {
        guard allowed, let torrentID = torrent.torrentID else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        let serviceClient = try beginMutation(operation)
        do {
            let result = try await action(serviceClient, torrentID)
            activeMutation = nil
            await refresh()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func remove(
        _ torrent: TorrentCoreTorrentSummary,
        deleteData: Bool
    ) async throws -> TorrentCoreActionResult {
        guard canRemove(torrent), let torrentID = torrent.torrentID else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        let serviceClient = try beginMutation(.remove)
        do {
            let result = try await serviceClient.remove(id: torrentID, deleteData: deleteData)
            activeMutation = nil
            if context == .torrentDetail(torrentID) {
                torrentDetail.reset()
            } else {
                await refresh()
            }
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func refreshMetadata(
        _ torrent: TorrentCoreTorrentSummary
    ) async throws -> TorrentCoreActionResult {
        guard canRefreshMetadata(torrent), let torrentID = torrent.torrentID else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        return try await performTorrentMutation(.refreshMetadata) { serviceClient in
            try await serviceClient.refreshMetadata(id: torrentID)
        }
    }

    public func resetMetadataSession(
        _ torrent: TorrentCoreTorrentSummary
    ) async throws -> TorrentCoreActionResult {
        guard canResetMetadataSession(torrent), let torrentID = torrent.torrentID else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        return try await performTorrentMutation(.resetMetadata) { serviceClient in
            try await serviceClient.resetMetadataSession(id: torrentID)
        }
    }

    public func retryCompletionCallback(
        _ torrent: TorrentCoreTorrentSummary
    ) async throws -> TorrentCoreActionResult {
        guard canRetryCompletionCallback(torrent), let torrentID = torrent.torrentID else {
            throw connectionState.isConnected
                ? TorrentCoreFeatureActionError.capabilityUnavailable
                : TorrentCoreFeatureActionError.offline
        }
        return try await performTorrentMutation(.retryCompletionCallback) { serviceClient in
            try await serviceClient.retryCompletionCallback(id: torrentID)
        }
    }

    public func deleteOrphanedLogs() async throws -> TorrentCoreDeleteOrphanedLogsResult {
        let serviceClient = try beginMutation(.deleteOrphanedLogs)
        do {
            let result = try await serviceClient.deleteOrphanedLogs()
            activeMutation = nil
            await refresh()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func cleanupLogs(upToDate: String) async throws -> TorrentCoreCleanupResult {
        let serviceClient = try beginMutation(.cleanupLogs)
        do {
            let result = try await serviceClient.cleanupLogs(upToDate: upToDate)
            activeMutation = nil
            logs.reset()
            activityLogFilterOptions.reset()
            slowOperations.reset()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func cleanupHistory(upToDate: String) async throws -> TorrentCoreCleanupResult {
        let serviceClient = try beginMutation(.cleanupHistory)
        do {
            let result = try await serviceClient.cleanupHistory(upToDate: upToDate)
            activeMutation = nil
            history.reset()
            historyFilterOptions.reset()
            historyDetail.reset()
            abandonedHistory.reset()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func updateRuntimeSettings(
        _ update: TorrentCoreRuntimeSettingsUpdate
    ) async throws -> TorrentCoreRuntimeSettings {
        let serviceClient = try beginMutation(.updateRuntimeSettings)
        do {
            let result = try await serviceClient.updateRuntimeSettings(update)
            activeMutation = nil
            runtimeSettings.succeed(result, at: now())
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func updateCategory(
        key: String,
        update: TorrentCoreCategoryUpdate
    ) async throws -> TorrentCoreCategory {
        let serviceClient = try beginMutation(.updateCategory)
        do {
            let result = try await serviceClient.updateCategory(key: key, update: update)
            activeMutation = nil
            var values = categories.value ?? []
            if let index = values.firstIndex(where: { $0.key == key }) {
                values[index] = result
            } else {
                values.append(result)
            }
            values.sort { $0.sortOrder < $1.sortOrder }
            categories.succeed(values, at: now())
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    public func restartService() async throws -> TorrentCoreServiceRestartResult {
        guard let restartingProfile = activeProfile else {
            throw TorrentCoreFeatureActionError.offline
        }
        let serviceClient = try beginMutation(.restartService)
        do {
            let result = try await serviceClient.restartService()
            connectionState = .notConnected(profileID: restartingProfile.id)

            if restartRecoveryDelay > 0 {
                try await sleeper.sleep(for: restartRecoveryDelay)
            }
            for attempt in 0..<15 {
                do {
                    let serviceHealth = try await serviceClient.probe()
                    let status = try await serviceClient.hostStatus()
                    guard activeProfile?.id == restartingProfile.id else {
                        throw TorrentCoreClientError.cancelled
                    }
                    health = serviceHealth
                    acceptHostStatus(status, for: context)
                    connectionState = .connected(
                        profileID: restartingProfile.id,
                        connectedAt: now()
                    )
                    activeMutation = nil
                    await refresh()
                    return result
                } catch TorrentCoreClientError.cancelled {
                    throw TorrentCoreClientError.cancelled
                } catch where attempt < 14 {
                    try await sleeper.sleep(for: 2)
                }
            }

            throw TorrentCoreClientError.offline
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    private func performTorrentMutation(
        _ operation: TorrentCoreOperation,
        request: (any TorrentCoreServiceClientProtocol) async throws -> TorrentCoreActionResult
    ) async throws -> TorrentCoreActionResult {
        let serviceClient = try beginMutation(operation)
        do {
            let result = try await request(serviceClient)
            activeMutation = nil
            await refresh()
            return result
        } catch {
            activeMutation = nil
            await handleMutationFailure(error)
            throw error
        }
    }

    private func beginMutation(
        _ operation: TorrentCoreOperation
    ) throws -> any TorrentCoreServiceClientProtocol {
        guard connectionState.isConnected, let client else {
            throw TorrentCoreFeatureActionError.offline
        }
        guard activeMutation == nil else {
            throw TorrentCoreFeatureActionError.actionAlreadyInProgress
        }
        activeMutation = operation
        return client
    }

    private func handleMutationFailure(_ error: any Error) async {
        if isConnectivityFailure(error), let profileID = activeProfile?.id {
            connectionState = .offline(
                profileID: profileID,
                attemptedAt: now(),
                message: errorMessage(error)
            )
        }
        if case let TorrentCoreClientError.timedOut(_, outcomeUncertain) = error, outcomeUncertain {
            await refresh()
        }
    }

    private func refresh(
        _ requestedContext: TorrentCoreFeatureContext,
        expectedGeneration: Int?
    ) async {
        guard let requestedProfile = activeProfile, requestedContext != .none else {
            return
        }
        await performRefresh(
            profile: requestedProfile,
            context: requestedContext,
            expectedGeneration: expectedGeneration
        )
    }

    private func resetRemoteState() {
        generation += 1
        client = nil
        clientProfileID = nil
        health = nil
        resetFeatureSnapshots()
        allowedValues.reset()
        allowedValuesNeedReload = false
        activeMutation = nil

        if let profileID = preferences.activeProfileID {
            connectionState = .notConnected(profileID: profileID)
        } else {
            connectionState = .noProfile
        }
    }

    private func resetFeatureSnapshots() {
        hostStatus.reset()
        torrents.reset()
        torrentDetail.reset()
        categories.reset()
        history.reset()
        historyFilterOptions.reset()
        historyDetail.reset()
        abandonedHistory.reset()
        logs.reset()
        activityLogFilterOptions.reset()
        slowOperations.reset()
        peers.reset()
        trackers.reset()
        runtimeSettings.reset()
    }

    private func ensureUniqueAddress(_ baseURL: URL, excluding profileID: UUID?) throws {
        let normalizedAddress = baseURL.absoluteString.lowercased()
        if preferences.profiles.contains(where: {
            $0.id != profileID && $0.baseURL.absoluteString.lowercased() == normalizedAddress
        }) {
            throw TorrentCoreConnectionProfileError.duplicateAddress
        }
    }

    private func serviceClient(
        for profile: TorrentCoreConnectionProfile
    ) throws -> any TorrentCoreServiceClientProtocol {
        if clientProfileID == profile.id, let client {
            return client
        }
        let newClient = try clientFactory.makeClient(baseURL: profile.baseURL)
        client = newClient
        clientProfileID = profile.id
        return newClient
    }

    private func performRefresh(
        profile: TorrentCoreConnectionProfile,
        context: TorrentCoreFeatureContext,
        expectedGeneration: Int?
    ) async {
        beginLoading(context)
        do {
            let serviceClient = try serviceClient(for: profile)
            let newlyLoadedHost = try await ensureConnected(
                serviceClient,
                profile: profile,
                forceProbe: context == .connection,
                expectedGeneration: expectedGeneration,
                context: context
            )
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }

            try await refreshContext(
                context,
                serviceClient: serviceClient,
                newlyLoadedHost: newlyLoadedHost,
                profile: profile,
                expectedGeneration: expectedGeneration
            )
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            // A Service restart found by this refresh loads the new Service's lists before the refresh ends.
            if allowedValues.value == nil || allowedValuesNeedReload {
                try await loadAllowedValues(
                    serviceClient,
                    profile: profile,
                    context: context,
                    expectedGeneration: expectedGeneration
                )
            }
        } catch {
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ),
                  !(error is CancellationError)
            else {
                return
            }
            let message = errorMessage(error)
            markContextFailure(context, message: message)
            if isConnectivityFailure(error) {
                connectionState = .offline(profileID: profile.id, attemptedAt: now(), message: message)
            }
        }
    }

    private func refreshContext(
        _ context: TorrentCoreFeatureContext,
        serviceClient: any TorrentCoreServiceClientProtocol,
        newlyLoadedHost: TorrentCoreHostStatus?,
        profile: TorrentCoreConnectionProfile,
        expectedGeneration: Int?
    ) async throws {
        switch context {
        case .none:
            return
        case .connection:
            return
        case .dashboard:
            // The Dashboard shows the host status only; its lifecycle event feed was removed (UI-001 slice 11,
            // TUI-008).
            let status = try await loadHostStatus(serviceClient, newlyLoadedHost: newlyLoadedHost)
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            acceptHostStatus(status, for: context, at: now())
        case .torrents:
            async let statusRequest = loadHostStatus(serviceClient, newlyLoadedHost: newlyLoadedHost)
            async let summariesRequest = serviceClient.torrents()
            let (status, summaries) = try await (statusRequest, summariesRequest)
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            let completedAt = now()
            acceptHostStatus(status, for: context, at: completedAt)
            torrents.succeed(summaries, at: completedAt)
        case let .torrentDetail(torrentID):
            let detail = try await serviceClient.torrent(id: torrentID)
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            torrentDetail.succeed(detail, at: now())
        case let .torrentListAndDetail(torrentID):
            async let statusRequest = loadHostStatus(serviceClient, newlyLoadedHost: newlyLoadedHost)
            async let summariesRequest = serviceClient.torrents()
            let (status, summaries) = try await (statusRequest, summariesRequest)
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            let completedAt = now()
            acceptHostStatus(status, for: context, at: completedAt)
            torrents.succeed(summaries, at: completedAt)

            guard summaries.contains(where: { $0.torrentID == torrentID }) else {
                torrentDetail.reset()
                return
            }

            do {
                let detail = try await serviceClient.torrent(id: torrentID)
                guard isCurrent(
                    profile: profile,
                    context: context,
                    expectedGeneration: expectedGeneration
                ) else {
                    return
                }
                torrentDetail.succeed(detail, at: now())
            } catch {
                guard isCurrent(
                    profile: profile,
                    context: context,
                    expectedGeneration: expectedGeneration
                ),
                      !(error is CancellationError)
                else {
                    return
                }
                let message = errorMessage(error)
                torrentDetail.fail(message: message)
                if isConnectivityFailure(error) {
                    connectionState = .offline(
                        profileID: profile.id,
                        attemptedAt: now(),
                        message: message
                    )
                }
            }
        case .addMagnet:
            let availableCategories = try await serviceClient.categories()
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            categories.succeed(availableCategories, at: now())
        case let .history(query, selectedTorrentID):
            async let statusRequest = loadHostStatus(serviceClient, newlyLoadedHost: newlyLoadedHost)
            async let historyRequest = serviceClient.history(query: query)
            async let abandonedRequest = serviceClient.history(
                // No row limit, so the count always matches what Show Abandoned lists (UI-001 slice 6).
                query: .init(outcome: .abandoned)
            )
            let (status, historyValues, abandonedValues) = try await (
                statusRequest,
                historyRequest,
                abandonedRequest
            )
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            let completedAt = now()
            acceptHostStatus(status, for: context, at: completedAt)
            history.succeed(historyValues, at: completedAt)
            abandonedHistory.succeed(abandonedValues, at: completedAt)

            if let selectedTorrentID {
                let detail = try await serviceClient.historyDetail(torrentID: selectedTorrentID)
                guard isCurrent(
                    profile: profile,
                    context: context,
                    expectedGeneration: expectedGeneration
                ) else {
                    return
                }
                historyDetail.succeed(detail, at: now())
            } else {
                historyDetail.reset()
            }
        case let .logs(query):
            let values = try await serviceClient.logs(query: query)
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            logs.succeed(values, at: now())
        case let .peers(torrentID):
            let values = try await serviceClient.peers(torrentID: torrentID)
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            peers.succeed(values, at: now())
        case let .trackers(torrentID):
            let values = try await serviceClient.trackers(torrentID: torrentID)
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            trackers.succeed(values, at: now())
        case .serviceSettings:
            async let settingsRequest = serviceClient.runtimeSettings()
            async let categoriesRequest = serviceClient.categories()
            let (settings, availableCategories) = try await (
                settingsRequest,
                categoriesRequest
            )
            guard isCurrent(
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            ) else {
                return
            }
            let completedAt = now()
            runtimeSettings.succeed(settings, at: completedAt)
            categories.succeed(availableCategories, at: completedAt)
        }
    }

    private func loadAllowedValues(
        _ serviceClient: any TorrentCoreServiceClientProtocol,
        profile: TorrentCoreConnectionProfile,
        context: TorrentCoreFeatureContext,
        expectedGeneration: Int?
    ) async throws {
        allowedValues.beginLoading()
        do {
            let values = try await serviceClient.allowedValues()
            guard isCurrent(profile: profile, context: context, expectedGeneration: expectedGeneration) else {
                throw CancellationError()
            }
            allowedValues.succeed(values, at: now())
            allowedValuesNeedReload = false
        } catch let error as CancellationError {
            throw error
        } catch {
            let reason = errorMessage(error)
            allowedValues.fail(message: reason)
            throw AllowedValuesLoadFailure(reason: reason, isConnectivityFailure: isConnectivityFailure(error))
        }
    }

    private func ensureConnected(
        _ serviceClient: any TorrentCoreServiceClientProtocol,
        profile: TorrentCoreConnectionProfile,
        forceProbe: Bool,
        expectedGeneration: Int?,
        context: TorrentCoreFeatureContext
    ) async throws -> TorrentCoreHostStatus? {
        if connectionState.isConnected && !forceProbe {
            return nil
        }

        connectionState = .connecting(profileID: profile.id)
        let serviceHealth = try await serviceClient.probe()
        guard isCurrent(
            profile: profile,
            context: context,
            expectedGeneration: expectedGeneration
        ) else {
            throw CancellationError()
        }

        let loadedHost = try await serviceClient.hostStatus()
        guard isCurrent(
            profile: profile,
            context: context,
            expectedGeneration: expectedGeneration
        ) else {
            throw CancellationError()
        }

        health = serviceHealth
        acceptHostStatus(loadedHost, for: context)
        // The lists are part of connecting (operator, 2026-12-06): without them the pickers cannot be used, so a
        // failure is a failed connection and the next refresh tries again.
        if allowedValues.value == nil || allowedValuesNeedReload {
            try await loadAllowedValues(
                serviceClient,
                profile: profile,
                context: context,
                expectedGeneration: expectedGeneration
            )
        }
        connectionState = .connected(profileID: profile.id, connectedAt: now())
        return loadedHost
    }

    private func loadHostStatus(
        _ serviceClient: any TorrentCoreServiceClientProtocol,
        newlyLoadedHost: TorrentCoreHostStatus?
    ) async throws -> TorrentCoreHostStatus {
        if let newlyLoadedHost {
            return newlyLoadedHost
        }
        return try await serviceClient.hostStatus()
    }

    private func acceptHostStatus(
        _ status: TorrentCoreHostStatus,
        for context: TorrentCoreFeatureContext,
        at completedAt: Date? = nil
    ) {
        let previousInstanceID = hostStatus.value?.serviceInstanceID
        let changedInstance = previousInstanceID != nil
            && status.serviceInstanceID != nil
            && previousInstanceID != status.serviceInstanceID
        if changedInstance {
            resetFeatureSnapshots()
            allowedValuesNeedReload = true
            beginLoading(context)
        }
        hostStatus.succeed(status, at: completedAt ?? now())
    }

    private func beginLoading(_ context: TorrentCoreFeatureContext) {
        switch context {
        case .dashboard:
            hostStatus.beginLoading()
        case .torrents:
            torrents.beginLoading()
        case .torrentDetail:
            torrentDetail.beginLoading()
        case .torrentListAndDetail:
            torrents.beginLoading()
            torrentDetail.beginLoading()
        case .addMagnet:
            categories.beginLoading()
        case .history:
            history.beginLoading()
            abandonedHistory.beginLoading()
            historyDetail.beginLoading()
        case .logs:
            logs.beginLoading()
        case .peers:
            peers.beginLoading()
        case .trackers:
            trackers.beginLoading()
        case .serviceSettings:
            runtimeSettings.beginLoading()
            categories.beginLoading()
        case .none, .connection:
            break
        }
    }

    private func markContextFailure(_ context: TorrentCoreFeatureContext, message: String) {
        switch context {
        case .dashboard:
            hostStatus.fail(message: message)
        case .torrents:
            torrents.fail(message: message)
        case .torrentDetail:
            torrentDetail.fail(message: message)
        case .torrentListAndDetail:
            torrents.fail(message: message)
            torrentDetail.fail(message: message)
        case .addMagnet:
            categories.fail(message: message)
        case .history:
            history.fail(message: message)
            abandonedHistory.fail(message: message)
            historyDetail.fail(message: message)
        case .logs:
            logs.fail(message: message)
        case .peers:
            peers.fail(message: message)
        case .trackers:
            trackers.fail(message: message)
        case .serviceSettings:
            runtimeSettings.fail(message: message)
            categories.fail(message: message)
        case .none, .connection:
            break
        }
    }

    private func isCurrent(
        profile: TorrentCoreConnectionProfile,
        context: TorrentCoreFeatureContext,
        expectedGeneration: Int?
    ) -> Bool {
        guard activeProfile?.id == profile.id, !Task.isCancelled else {
            return false
        }
        guard let expectedGeneration else {
            return true
        }
        return generation == expectedGeneration && self.context == context
    }

    private func isConnectivityFailure(_ error: any Error) -> Bool {
        if let failure = error as? AllowedValuesLoadFailure {
            return failure.isConnectivityFailure
        }
        return switch error {
        case TorrentCoreClientError.offline,
             TorrentCoreClientError.timedOut,
             TorrentCoreClientError.transport,
             TorrentCoreClientError.unexpectedService,
             TorrentCoreClientError.unsupportedAPIVersion,
             TorrentCoreClientError.invalidPayload:
            true
        default:
            false
        }
    }

    private func errorMessage(_ error: any Error) -> String {
        if let localizedError = error as? LocalizedError,
           let description = localizedError.errorDescription
        {
            return description
        }
        return error.localizedDescription
    }
}

/// The lists of allowed values could not be loaded (UI-001 slice 8, wording agreed 2026-12-06).
struct AllowedValuesLoadFailure: LocalizedError {
    let reason: String
    let isConnectivityFailure: Bool

    var errorDescription: String? {
        "The lists of allowed values could not be loaded: \(reason)"
    }
}
