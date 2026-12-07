import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing
@testable import TorrentCoreAPI
@testable import TorrentCoreFeatures
@testable import TorrentCoreSupport

@Test
func sharedTargetsExposeTheSameProductIdentity() {
    #expect(TorrentCoreProduct.displayName == "TorrentCore")
    #expect(TorrentCoreAPIFoundation.productName == TorrentCoreProduct.displayName)
    #expect(TorrentCoreFeatureFoundation.productName == TorrentCoreProduct.displayName)
}

@Test
func torrentListPresentationShowsWaitReasonAndQueuePosition() {
    var summary = TorrentCorePreviewFixtures.downloadingTorrent
    summary.waitReason = TorrentCoreWaitReason(rawValue: "WaitingForMetadataSlot")
    summary.queuePosition = 27

    let item = TorrentCoreTorrentListItem(summary: summary)

    #expect(item.wait == "Waiting For Metadata Slot · #27")

    summary.waitReason = .automaticallyYieldedDownload
    summary.queuePosition = 8
    #expect(
        TorrentCoreTorrentListItem(summary: summary).wait
            == "Automatically Yielded · #8"
    )
}

@Test
func torrentListPresentationShowsPriorityOrdinaryAndHeldPositions() {
    var priority = TorrentCorePreviewFixtures.downloadingTorrent
    priority.waitReason = .waitingForDownloadSlot
    priority.priorityQueuePosition = 2
    priority.queuePosition = 19
    #expect(
        TorrentCoreTorrentListItem(summary: priority).wait
            == "Waiting For Download Slot · Priority #2 · Queue #19"
    )

    var held = priority
    held.waitReason = .heldByOperator
    held.priorityQueuePosition = nil
    held.queuePosition = nil
    held.heldQueuePosition = 3
    #expect(TorrentCoreTorrentListItem(summary: held).wait == "Held By Operator · Held #3")
}

@Test
func sharedHelpCatalogCoversEveryServiceSetting() {
    #expect(TorrentCoreHelpCatalog.Settings.all.count == 55)
    #expect(
        Set(TorrentCoreHelpCatalog.Settings.all.map(\.label)).count
            == TorrentCoreHelpCatalog.Settings.all.count
    )
    #expect(TorrentCoreHelpCatalog.Settings.seedingStopMode.detail.contains("live"))
    #expect(TorrentCoreHelpCatalog.Settings.engineEncryptionMode.detail.contains("restart"))
    #expect(TorrentCoreHelpCatalog.Settings.metadataResolutionTimeSliceMinutes.detail.contains("lone resolver"))
    #expect(TorrentCoreHelpCatalog.Settings.downloadNoProgressTimeSliceMinutes.detail.contains("completed-piece"))
    #expect(TorrentCoreHelpCatalog.Settings.automaticMetadataResetStuckThresholdSeconds.detail.contains("quarantines"))
    #expect(TorrentCoreHelpCatalog.Settings.categoryDownloadRootPath.detail.contains("Existing"))
}

@Test
func runtimeSettingsDraftAndRequestPreserveAdditiveSettings() throws {
    var settings = TorrentCorePreviewFixtures.runtimeSettings
    settings.metadataResolutionTimeSliceMinutes = 21
    settings.priorityMetadataAttempts = 6
    settings.downloadNoProgressTimeSliceMinutes = 17
    settings.automaticMetadataResetStuckThresholdSeconds = 45
    settings.vpnEgressValidationEnabled = true
    settings.vpnEgressValidationEndpoint = "https://vpn-check.example.test/ip"
    settings.vpnEgressDirectIspCidrs = ["198.51.100.0/24"]
    settings.vpnEgressDegradedCheckIntervalSeconds = 30
    settings.vpnEgressReadyCheckIntervalSeconds = 120
    settings.vpnEgressRequestTimeoutSeconds = 5
    settings.vpnEgressEngineSuspensionTimeoutSeconds = 7
    settings.vpnRecoveryProvider = "PIA"
    settings.expressVPNAutomaticRecoveryMode = "AnyValidationFailure"
    settings.expressVPNRecoveryDelaySeconds = 181
    settings.expressVPNUnavailableLaunchDelaySeconds = 301
    settings.requiredVideoExtensions = [".mkv", ".mp4", ".avi"]
    settings.prohibitedPayloadExtensions = [".exe", ".iso", ".7z", ".zip"]
    settings.runtimeTickDurationSummaryEnabled = true

    let update = TorrentCoreRuntimeSettingsUpdate(settings: settings)
    #expect(update.metadataResolutionTimeSliceMinutes == 21)
    #expect(update.priorityMetadataAttempts == 6)
    #expect(update.downloadNoProgressTimeSliceMinutes == 17)
    #expect(update.automaticMetadataResetStuckThresholdSeconds == 45)
    #expect(update.vpnEgressValidationEnabled)
    #expect(update.vpnEgressDirectIspCidrs == ["198.51.100.0/24"])
    #expect(update.vpnEgressEngineSuspensionTimeoutSeconds == 7)
    #expect(update.vpnRecoveryProvider == "PIA")
    #expect(update.expressVPNAutomaticRecoveryMode == "AnyValidationFailure")
    #expect(update.expressVPNRecoveryDelaySeconds == 181)
    #expect(update.expressVPNUnavailableLaunchDelaySeconds == 301)
    #expect(update.runtimeTickDurationSummaryEnabled)

    let request = Components.Schemas.UpdateRuntimeSettingsRequest(update)
    let data = try JSONEncoder().encode(request)
    let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(body["metadataResolutionTimeSliceMinutes"] as? Int == 21)
    #expect(body["priorityMetadataAttempts"] as? Int == 6)
    #expect(body["downloadNoProgressTimeSliceMinutes"] as? Int == 17)
    #expect(body["automaticMetadataResetStuckThresholdSeconds"] as? Int == 45)
    #expect(body["vpnEgressValidationEnabled"] as? Bool == true)
    #expect(body["vpnEgressValidationEndpoint"] as? String == "https://vpn-check.example.test/ip")
    #expect(body["vpnEgressDirectIspCidrs"] as? [String] == ["198.51.100.0/24"])
    #expect(body["vpnEgressDegradedCheckIntervalSeconds"] as? Int == 30)
    #expect(body["vpnEgressReadyCheckIntervalSeconds"] as? Int == 120)
    #expect(body["vpnEgressRequestTimeoutSeconds"] as? Int == 5)
    #expect(body["vpnEgressEngineSuspensionTimeoutSeconds"] as? Int == 7)
    #expect(body["vpnRecoveryProvider"] as? String == "PIA")
    #expect(body["expressVpnAutomaticRecoveryMode"] as? String == "AnyValidationFailure")
    #expect(body["expressVpnRecoveryDelaySeconds"] as? Int == 181)
    #expect(body["expressVpnUnavailableLaunchDelaySeconds"] as? Int == 301)
    #expect(body["requiredVideoExtensions"] as? [String] == [".mkv", ".mp4", ".avi"])
    #expect(body["prohibitedPayloadExtensions"] as? [String] == [".exe", ".iso", ".7z", ".zip"])
    #expect(body["runtimeTickDurationSummaryEnabled"] as? Bool == true)
}

@Test
func callbackFeedbackSummaryUsesDisplayMessageThenFinalResult() {
    var feedback = TorrentCorePreviewFixtures.completionCallbackFeedback

    #expect(
        TorrentCoreCompletionCallbackPresentation.feedbackSummary(feedback)
            == "TVMaze accepted the completed download."
    )

    feedback.displayMessage = " "
    #expect(TorrentCoreCompletionCallbackPresentation.feedbackSummary(feedback) == "Success")

    feedback.finalState = " "
    #expect(TorrentCoreCompletionCallbackPresentation.feedbackSummary(feedback) == nil)
    #expect(TorrentCoreCompletionCallbackPresentation.feedbackSummary(nil) == nil)
}

@Test
func operatorPresentationMatchesWebUITerms() {
    // Callback state labels come from the Service (UI-001 A-03); the Kit keeps no copy of them.
    #expect(TorrentCoreDisplayFormatter.operatorValue("Unknown") == "—")
    #expect(TorrentCoreDisplayFormatter.operatorValue(" ") == "—")
    #expect(TorrentCoreDisplayFormatter.operatorValue(nil) == "—")
    #expect(TorrentCoreDisplayFormatter.operatorValue("Success") == "Success")
}

@Test
func timestampPresentationIsLocalTwentyFourHourWithSeconds() throws {
    var components = DateComponents()
    components.calendar = Calendar.current
    components.year = 2026
    components.month = 7
    components.day = 27
    components.hour = 4
    components.minute = 29
    components.second = 5

    let date = try #require(components.date)
    #expect(TorrentCoreDisplayFormatter.timestamp(date) == "2026-07-27 04:29:05")
    #expect(TorrentCoreDisplayFormatter.timestampText(date) == "2026-07-27 04:29:05")
    components.hour = 0
    #expect(TorrentCoreDisplayFormatter.timestamp(try #require(components.date)) == "2026-07-27 00:29:05")
    components.hour = 16
    #expect(TorrentCoreDisplayFormatter.timestamp(try #require(components.date)) == "2026-07-27 16:29:05")
    #expect(TorrentCoreDisplayFormatter.timestamp(nil) == "—")
}

@Test
func sizesAndRatesUseKilobytesAndDashBelowHalfAKilobyte() {
    #expect(TorrentCoreDisplayFormatter.bytes(nil) == "—")
    #expect(TorrentCoreDisplayFormatter.bytes(0) == "—")
    #expect(TorrentCoreDisplayFormatter.bytes(28) == "—")
    #expect(TorrentCoreDisplayFormatter.bytes(499) == "—")
    #expect(TorrentCoreDisplayFormatter.bytes(-1) == "—")
    #expect(TorrentCoreDisplayFormatter.bytes(500) == "1 KB")
    #expect(TorrentCoreDisplayFormatter.bytes(28_400) == "28 KB")
    #expect(TorrentCoreDisplayFormatter.bytes(1_234_567) == "1.2 MB")
    #expect(TorrentCoreDisplayFormatter.bytes(5_000_000_000) == "5 GB")
    #expect(TorrentCoreDisplayFormatter.rate(0) == "—")
    #expect(TorrentCoreDisplayFormatter.rate(28) == "—")
    #expect(TorrentCoreDisplayFormatter.rate(28_400) == "28 KB/s")
    #expect(TorrentCoreDisplayFormatter.rate(1_234_567) == "1.2 MB/s")
}

@Test
func durationsShowHoursMinutesSecondsCountingPastADay() {
    #expect(TorrentCoreDisplayFormatter.duration(seconds: 0) == "00:00:00")
    #expect(TorrentCoreDisplayFormatter.duration(seconds: 3_900) == "01:05:00")
    #expect(TorrentCoreDisplayFormatter.duration(seconds: 93_912) == "26:05:12")
    #expect(TorrentCoreDisplayFormatter.duration(seconds: -1) == "—")
}

@Test
func tablePageSizesMatchTheBaseline() {
    #expect(TorrentCoreTablePageSize.allCases.map(\.rawValue) == [25, 50, 100, 250, 1_000, 5_000])
    #expect(TorrentCoreTablePageSize.defaultValue == .twentyFive)
}

@Test
func storedCodesShowAsWords() {
    #expect(TorrentCoreDisplayFormatter.codeWords("automatic_cleanup") == "Automatic Cleanup")
    #expect(TorrentCoreDisplayFormatter.codeWords("manual_remove") == "Manual Remove")
    #expect(TorrentCoreDisplayFormatter.codeWords("manual_remove_delete_data") == "Manual Remove Delete Data")
    #expect(TorrentCoreDisplayFormatter.codeWords("executable_payload_rejected") == "Executable Payload Rejected")
    #expect(TorrentCoreDisplayFormatter.codeWords("media_payload_rejected") == "Media Payload Rejected")
    #expect(TorrentCoreDisplayFormatter.codeWords("ManualRemovalWithData") == "Manual Removal With Data")
    #expect(TorrentCoreDisplayFormatter.codeWords("ResolvingMetadata") == "Resolving Metadata")
    #expect(TorrentCoreDisplayFormatter.codeWords("Abandoned") == "Abandoned")
    #expect(TorrentCoreDisplayFormatter.codeWords("runtime") == "Runtime")
    #expect(TorrentCoreDisplayFormatter.codeWords("vpn") == "VPN")
    #expect(TorrentCoreDisplayFormatter.codeWords("VPNCheck") == "VPN Check")
    #expect(TorrentCoreDisplayFormatter.codeWords("Unknown") == "—")
    #expect(TorrentCoreDisplayFormatter.codeWords(" ") == "—")
    #expect(TorrentCoreDisplayFormatter.codeWords(nil) == "—")
}

@Test
func initialSliceBuildsDeterministicRequestsAndDecodesFixtures() async throws {
    let recorder = RequestRecorder()
    let transport = FixtureTransport(recorder: recorder)
    let client = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )
    let torrentID = try #require(UUID(uuidString: FixturePayloads.torrentID))

    let health = try await client.probe()
    let host = try await client.hostStatus()
    let lifecycle = try await client.dashboardLifecycle()
    let torrents = try await client.torrents()
    let detail = try await client.torrent(id: torrentID)
    let categories = try await client.categories()
    let added = try await client.addMagnet("magnet:?xt=urn:btih:ABC", categoryKey: "tv")
    let paused = try await client.pause(id: torrentID)
    let resumed = try await client.resume(id: torrentID)
    let removed = try await client.remove(id: torrentID, deleteData: true)

    #expect(health.apiVersion == 1)
    #expect(host.serviceInstanceID?.uuidString == FixturePayloads.serviceInstanceID.uppercased())
    #expect(host.serviceBuild == "0123456789abcdef0123456789abcdef01234567")
    #expect(lifecycle.recentEvents.count == 1)
    #expect(torrents.first?.state.rawValue == "FutureTorrentState")
    #expect(torrents.first?.isDownloadYielded == true)
    #expect(torrents.first?.downloadNoProgressStartedAt != nil)
    #expect(torrents.first?.downloadLastYieldedAt != nil)
    #expect(detail.torrentID == torrentID)
    #expect(detail.isDownloadYielded == true)
    #expect(categories.first?.key == "tv")
    #expect(added.magnetURI == "magnet:?xt=urn:btih:ABC")
    #expect(paused.state == .paused)
    #expect(resumed.state == .downloading)
    #expect(removed.dataDeleted == true)

    let requests = await recorder.entries
    #expect(requests.map(\.operationID) == [
        "Health_Get",
        "Host_GetStatus",
        "Host_GetDashboardLifecycle",
        "Torrents_GetAll",
        "Torrents_GetById",
        "Categories_GetAll",
        "Torrents_Add",
        "Torrents_Pause",
        "Torrents_Resume",
        "Torrents_Remove",
    ])
    #expect(requests.map(\.method) == [
        "GET", "GET", "GET", "GET", "GET", "GET", "POST", "POST", "POST", "POST",
    ])
    #expect(requests[4].path == "/api/torrents/\(torrentID.uuidString)")
    #expect(requests[7].path == "/api/torrents/\(torrentID.uuidString)/pause")
    #expect(requests[8].path == "/api/torrents/\(torrentID.uuidString)/resume")
    #expect(requests[9].path == "/api/torrents/\(torrentID.uuidString)/remove")

    let addBody = try #require(requests[6].body).jsonObject
    #expect(addBody["magnetUri"] as? String == "magnet:?xt=urn:btih:ABC")
    #expect(addBody["categoryKey"] as? String == "tv")
    let removeBody = try #require(requests[9].body).jsonObject
    #expect(removeBody["deleteData"] as? Bool == true)
}

@Test
func logLevelQueriesMatchServiceContract() async throws {
    let recorder = RequestRecorder()
    let transport = FixtureTransport(recorder: recorder)
    let client = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )
    let levels: [(TorrentCoreActivityLogLevel, String)] = [
        (.debug, "0"),
        (.information, "1"),
        (.warning, "2"),
        (.error, "3"),
        (.critical, "4"),
    ]

    for (level, _) in levels {
        _ = try await client.logs(query: .init(take: 100, level: level))
    }

    let requests = await recorder.entries
    #expect(requests.map(\.operationID) == Array(repeating: "Logs_GetRecent", count: levels.count))
    let sentLevels: [String] = requests.compactMap { request -> String? in
        guard let path = request.path,
              let components = URLComponents(string: "http://torrentcore.test\(path)"),
              let value = components.queryItems?.first(where: { $0.name == "level" })?.value
        else {
            return nil
        }
        return value
    }
    #expect(sentLevels == levels.map { $0.1 })
}

@Test
func historyTorrentIDQueryMatchesServiceContract() async throws {
    let recorder = RequestRecorder()
    let transport = FixtureTransport(recorder: recorder)
    let client = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )
    let torrentID = try #require(UUID(uuidString: FixturePayloads.torrentID))

    _ = try await client.history(query: .init(torrentID: torrentID, rejectionReason: "MissingVideo", take: 500))

    let requests = await recorder.entries
    let request = try #require(requests.only)
    #expect(request.operationID == "History_GetAll")
    let path = try #require(request.path)
    let components = try #require(URLComponents(string: "http://torrentcore.test\(path)"))
    let queryItems = components.queryItems ?? []
    #expect(queryItems.contains { $0.name.lowercased() == "includepayloadrejection" && $0.value == "true" })
    #expect(queryItems.contains { $0.name.lowercased() == "rejectionreason" && $0.value == "MissingVideo" })
    #expect(queryItems.first(where: { $0.name == "TorrentId" })?.value == torrentID.uuidString)
    #expect(queryItems.first(where: { $0.name == "Take" })?.value == "500")
}

@Test
func historyAndLogDateRangesGoToTheSecondWithNoRowLimit() async throws {
    let recorder = RequestRecorder()
    let transport = FixtureTransport(recorder: recorder)
    let client = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )
    let from = Date(timeIntervalSince1970: 1_796_515_200) // 2026-12-06 00:00:00 UTC
    let to = from.addingTimeInterval(86_399)

    _ = try await client.history(query: .init(fromUTC: from, toUTC: to))
    _ = try await client.logs(query: .init(take: TorrentCoreLogQuery.allRows, fromUTC: from, toUTC: to))

    let requests = await recorder.entries
    #expect(requests.count == 2)
    let items = try requests.map { request -> [URLQueryItem] in
        let path = try #require(request.path)
        return try #require(URLComponents(string: "http://torrentcore.test\(path)")).queryItems ?? []
    }
    #expect(items[0].first(where: { $0.name == "FromUtc" })?.value == "2026-12-06T00:00:00.000Z")
    #expect(items[0].first(where: { $0.name == "ToUtc" })?.value == "2026-12-06T23:59:59.000Z")
    #expect(!items[0].contains { $0.name.lowercased() == "take" })
    #expect(items[1].first(where: { $0.name == "take" })?.value == "0")
    #expect(items[1].first(where: { $0.name == "fromUtc" })?.value == "2026-12-06T00:00:00.000Z")
}

@Test
func trackersReadTheAddressAndNeverAsNoValue() async throws {
    let recorder = RequestRecorder()
    let transport = FixtureTransport(recorder: recorder)
    let client = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )

    let trackers = try await client.trackers(torrentID: #require(UUID(uuidString: FixturePayloads.torrentID)))

    #expect(trackers.count == 2)
    #expect(trackers[0].address == "tracker.example.org:6969")
    #expect(trackers[0].timeSinceLastAnnounceSeconds == 94)
    #expect(trackers[0].timeSinceLastScrapeSeconds == nil)
    // An older Service sends no address; the tracker still reads.
    #expect(trackers[1].address == nil)
    #expect(trackers[1].timeSinceLastAnnounceSeconds == nil)
    #expect(await recorder.entries.map(\.operationID) == ["Torrents_GetTrackers"])
}

@Test
func allowedValuesReasonsAndLabelsComeFromTheService() async throws {
    let recorder = RequestRecorder()
    let transport = FixtureTransport(recorder: recorder)
    let client = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )

    let values = try await client.allowedValues()
    let torrents = try await client.torrents()
    let detail = try await client.torrent(id: #require(UUID(uuidString: FixturePayloads.torrentID)))

    #expect(values.torrentStates == ["ResolvingMetadata", "Queued", "Downloading"])
    #expect(values.logLevels == [.init(level: .debug, name: "Debug"), .init(level: .warning, name: "Warning")])
    #expect(values.historyOutcomes == ["Active", "Removed", "Abandoned"])
    #expect(values.seedingStopModes == [.init(value: "StopImmediately", label: "Stop immediately")])
    #expect(values.completedTorrentCleanupModes.first?.label == "After completion delay")
    #expect(values.engineEncryptionModes.first?.value == "EncryptedPreferred")
    #expect(values.vpnRecoveryModes.first?.label == "Direct ISP only")

    let summary = try #require(torrents.first)
    #expect(summary.canResetMetadataSession == false)
    #expect(summary.actionReasons.resume == "Only a paused torrent or one in error can be resumed.")
    #expect(
        summary.actionReasons.resetMetadataSession
            == "Only a torrent that is resolving metadata can reset its metadata session."
    )
    #expect(summary.actionReasons.pause == nil)
    #expect(summary.completionCallbackStateLabel == "Waiting For TVMaze")
    #expect(detail.canResetMetadataSession)
    #expect(await recorder.entries.first?.operationID == "Parameters_GetAllowedValues")
}

@Test
func filterOptionsUseDedicatedUnfilteredEndpoints() async throws {
    let recorder = RequestRecorder()
    let transport = FixtureTransport(recorder: recorder)
    let client = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )

    let historyOptions = try await client.historyFilterOptions()
    let logOptions = try await client.activityLogFilterOptions()

    #expect(historyOptions.categoryKeys == ["Movies", "TV"])
    #expect(historyOptions.states == ["Completed", "Downloading"])
    #expect(logOptions.categories == ["runtime", "torrent"])
    #expect(logOptions.eventTypes == ["runtime.operation.slow", "torrent.added"])

    let requests = await recorder.entries
    #expect(requests.map(\.operationID) == [
        "History_GetFilterOptions",
        "Logs_GetFilterOptions",
    ])
    #expect(requests.map(\.path) == [
        "/api/history/filter-options?includePayloadRejection=true",
        "/api/logs/filter-options",
    ])
}

@Test
func removeRefusedByTheServiceShowsTheServiceMessage() async throws {
    // UI-001 slice 8: remove declares 409, so its refusal reads as the Service's message, not an unexpected reply.
    let transport = FailureTransport(failure: .conflict)
    let serviceClient = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: transport,
        readTransport: transport,
        mutationTransport: transport
    )

    do {
        _ = try await serviceClient.remove(id: UUID(), deleteData: false)
        Issue.record("Expected a typed service error")
    } catch let TorrentCoreClientError.service(problem) {
        #expect(problem.code == "metadata_reset_in_progress")
        #expect(problem.detail == "An automatic metadata reset is already running.")
    }
}

@Test
func problemDetailsAndNetworkFailuresKeepTheirMeaning() async throws {
    let serviceClient = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: FailureTransport(failure: .problem),
        readTransport: FailureTransport(failure: .problem),
        mutationTransport: FailureTransport(failure: .problem)
    )

    do {
        _ = try await serviceClient.addMagnet("not-a-magnet")
        Issue.record("Expected a typed service error")
    } catch let TorrentCoreClientError.service(problem) {
        #expect(problem.code == "torrent.invalid_magnet")
        #expect(problem.target == "magnetUri")
        #expect(problem.traceID == "trace-123")
        #expect(problem.errors["magnetUri"] == ["A valid magnet URI is required."])
    }

    for (failure, expected) in [
        (FailureTransport.Failure.offline, "offline"),
        (.interrupted, "offline"),
        (.denied, "offline"),
        (.timeout, "timeout"),
        (.cancelled, "cancelled"),
    ] {
        let client = try TorrentCoreClient(
            baseURL: #require(URL(string: "http://torrentcore.test:7033")),
            healthTransport: FailureTransport(failure: failure),
            readTransport: FailureTransport(failure: failure),
            mutationTransport: FailureTransport(failure: failure)
        )
        do {
            _ = try await client.addMagnet("magnet:?xt=urn:btih:ABC")
            Issue.record("Expected \(expected) error")
        } catch TorrentCoreClientError.offline {
            #expect(expected == "offline")
        } catch let TorrentCoreClientError.timedOut(operation, outcomeUncertain) {
            #expect(expected == "timeout")
            #expect(operation == .addMagnet)
            #expect(outcomeUncertain)
        } catch TorrentCoreClientError.cancelled {
            #expect(expected == "cancelled")
        }
    }

    let readTimeoutClient = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: FailureTransport(failure: .timeout),
        readTransport: FailureTransport(failure: .timeout),
        mutationTransport: FailureTransport(failure: .timeout)
    )
    do {
        _ = try await readTimeoutClient.torrents()
        Issue.record("Expected a read timeout")
    } catch let TorrentCoreClientError.timedOut(operation, outcomeUncertain) {
        #expect(operation == .torrentList)
        #expect(!outcomeUncertain)
    }

    let invalidPayloadClient = try TorrentCoreClient(
        baseURL: #require(URL(string: "http://torrentcore.test:7033")),
        healthTransport: InvalidPayloadTransport(),
        readTransport: InvalidPayloadTransport(),
        mutationTransport: InvalidPayloadTransport()
    )
    do {
        _ = try await invalidPayloadClient.probe()
        Issue.record("Expected an invalid-payload error")
    } catch TorrentCoreClientError.invalidPayload {
        // Expected.
    }
}

@Test
func baseURLValidationIsNarrowAndPredictable() throws {
    #expect(
        try TorrentCoreClient.normalizedBaseURL(
            #require(URL(string: "http://ca-server.local:7033"))
        ).absoluteString == "http://ca-server.local:7033"
    )
    #expect(throws: TorrentCoreClientError.self) {
        try TorrentCoreClient.normalizedBaseURL(
            #require(URL(string: "ftp://ca-server.local:7033"))
        )
    }
}

@Test
func liveReadOnlyIntegrationProbe() async throws {
    guard let value = ProcessInfo.processInfo.environment["TORRENTCORE_INTEGRATION_BASE_URL"],
          let baseURL = URL(string: value)
    else {
        return
    }

    let client = try TorrentCoreClient(baseURL: baseURL)
    _ = try await liveStep("health") { try await client.probe() }
    _ = try await liveStep("host status") { try await client.hostStatus() }
    _ = try await liveStep("dashboard lifecycle") { try await client.dashboardLifecycle() }
    let torrents = try await liveStep("torrent list") { try await client.torrents() }
    _ = try await liveStep("categories") { try await client.categories() }
    let history = try await liveStep("history") {
        try await client.history(query: .init(take: 100))
    }
    _ = try await liveStep("logs") {
        try await client.logs(query: .init(take: 100))
    }
    _ = try await liveStep("runtime settings") {
        try await client.runtimeSettings()
    }
    if let torrentID = torrents.first?.torrentID {
        _ = try await liveStep("torrent detail") { try await client.torrent(id: torrentID) }
        _ = try await liveStep("peers") { try await client.peers(torrentID: torrentID) }
        _ = try await liveStep("trackers") {
            try await client.trackers(torrentID: torrentID)
        }
    }
    if let historyID = history.compactMap(\.torrentID).first {
        _ = try await liveStep("history detail") {
            try await client.historyDetail(torrentID: historyID)
        }
    }
}

@Test
func liveDisposableMutationSequence() async throws {
    let environment = ProcessInfo.processInfo.environment
    guard environment["TORRENTCORE_ALLOW_DISPOSABLE_MUTATION"] == "1" else {
        return
    }
    guard let baseURLValue = environment["TORRENTCORE_INTEGRATION_BASE_URL"],
          let baseURL = URL(string: baseURLValue),
          let magnetURI = environment["TORRENTCORE_DISPOSABLE_MAGNET_URI"],
          let expectedInfoHashValue = environment["TORRENTCORE_DISPOSABLE_INFO_HASH"],
          let categoryDisplayName = environment["TORRENTCORE_DISPOSABLE_CATEGORY"]
    else {
        throw LiveMutationSafetyError(
            "The live disposable mutation gate requires the base URL, magnet URI, expected info hash, and category."
        )
    }

    let expectedInfoHash = expectedInfoHashValue.lowercased()
    guard expectedInfoHash.count == 40,
          expectedInfoHash.unicodeScalars.allSatisfy({
              CharacterSet(charactersIn: "0123456789abcdef").contains($0)
          }),
          magnetURI.lowercased().contains("xt=urn:btih:\(expectedInfoHash)")
    else {
        throw LiveMutationSafetyError(
            "The expected 40-character info hash does not match the disposable magnet URI."
        )
    }

    let client = try TorrentCoreClient(baseURL: baseURL)
    _ = try await liveStep("mutation preflight health") { try await client.probe() }
    let host = try await liveStep("mutation preflight host status") {
        try await client.hostStatus()
    }
    guard host.supportsMagnetAdds,
          host.supportsPause,
          host.supportsResume,
          host.supportsRemove
    else {
        throw LiveMutationSafetyError(
            "The live host does not report all capabilities required by the disposable sequence."
        )
    }

    let categories = try await liveStep("mutation preflight categories") {
        try await client.categories()
    }
    let matchingCategories = categories.filter {
        $0.enabled && $0.displayName == categoryDisplayName
    }
    guard matchingCategories.count == 1,
          let categoryKey = matchingCategories[0].key,
          !categoryKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
        throw LiveMutationSafetyError(
            "The requested enabled category did not resolve to exactly one non-empty category key."
        )
    }

    let existingMatches = try await liveTorrents(
        matchingInfoHash: expectedInfoHash,
        client: client
    )
    guard existingMatches.isEmpty else {
        throw LiveMutationSafetyError(
            "The disposable info hash already exists on the host; no mutation was attempted."
        )
    }

    var createdTorrentID: UUID?
    do {
        let added = try await liveStep("add disposable magnet") {
            try await client.addMagnet(magnetURI, categoryKey: categoryKey)
        }
        let torrentID = try requireLiveTorrentID(added.torrentID, step: "add")
        guard added.infoHash?.lowercased() == expectedInfoHash,
              added.categoryKey == categoryKey
        else {
            createdTorrentID = torrentID
            throw LiveMutationSafetyError(
                "The add response did not match the approved info hash and resolved category."
            )
        }
        createdTorrentID = torrentID

        for observation in 1 ... 3 {
            let detail = try await liveStep("monitor disposable torrent \(observation)") {
                try await client.torrent(id: torrentID)
            }
            guard detail.infoHash?.lowercased() == expectedInfoHash else {
                throw LiveMutationSafetyError(
                    "The monitored torrent identity changed after add."
                )
            }
            print(
                "Disposable observation \(observation): "
                    + "state=\(detail.state.rawValue), "
                    + "progress=\(detail.progressPercent)"
            )
            if observation < 3 {
                try await Task.sleep(for: .seconds(2))
            }
        }

        _ = try await waitForLiveTorrent(
            client: client,
            id: torrentID,
            step: "wait for pause capability",
            accepting: \.canPause
        )
        let paused = try await liveStep("pause disposable torrent") {
            try await client.pause(id: torrentID)
        }
        guard paused.torrentID == torrentID else {
            throw LiveMutationSafetyError("The pause response returned a different torrent ID.")
        }
        _ = try await waitForLiveTorrent(
            client: client,
            id: torrentID,
            step: "confirm paused state"
        ) {
            $0.state == .paused && $0.canResume
        }

        let resumed = try await liveStep("resume disposable torrent") {
            try await client.resume(id: torrentID)
        }
        guard resumed.torrentID == torrentID else {
            throw LiveMutationSafetyError("The resume response returned a different torrent ID.")
        }
        _ = try await waitForLiveTorrent(
            client: client,
            id: torrentID,
            step: "confirm resumed state"
        ) {
            $0.state != .paused && $0.canPause
        }

        let removed = try await liveStep("remove disposable torrent and data") {
            try await client.remove(id: torrentID, deleteData: true)
        }
        guard removed.torrentID == torrentID,
              removed.dataDeleted == true
        else {
            throw LiveMutationSafetyError(
                "The remove response did not confirm the approved torrent ID and data deletion."
            )
        }
        let remaining = try await liveStep("confirm disposable torrent removal") {
            try await client.torrents()
        }
        guard !remaining.contains(where: { $0.torrentID == torrentID }) else {
            throw LiveMutationSafetyError(
                "The disposable torrent still appears in the authoritative list after removal."
            )
        }
        createdTorrentID = nil
    } catch {
        let primaryError = error
        let cleanupID: UUID?
        if let createdTorrentID {
            cleanupID = createdTorrentID
        } else {
            cleanupID = try await liveTorrents(
                matchingInfoHash: expectedInfoHash,
                client: client
            ).only
        }

        if let cleanupID {
            do {
                _ = try await client.remove(id: cleanupID, deleteData: true)
                let remaining = try await client.torrents()
                guard !remaining.contains(where: { $0.torrentID == cleanupID }) else {
                    throw LiveMutationSafetyError(
                        "The cleanup target remains in the authoritative torrent list."
                    )
                }
            } catch {
                throw LiveMutationSafetyError(
                    "The disposable sequence failed (\(primaryError)); cleanup also failed (\(error))."
                )
            }
        }
        throw primaryError
    }
}

private struct LiveProbeStepError: Error, CustomStringConvertible {
    let step: String
    let underlying: any Error

    var description: String {
        "\(step): \(underlying)"
    }
}

private struct LiveMutationSafetyError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

private func liveStep<Value>(
    _ step: String,
    operation: () async throws -> Value
) async throws -> Value {
    do {
        return try await operation()
    } catch {
        throw LiveProbeStepError(step: step, underlying: error)
    }
}

private func requireLiveTorrentID(_ id: UUID?, step: String) throws -> UUID {
    guard let id else {
        throw LiveMutationSafetyError(
            "The \(step) response did not include a torrent ID."
        )
    }
    return id
}

private func liveTorrents(
    matchingInfoHash expectedInfoHash: String,
    client: TorrentCoreClient
) async throws -> [UUID] {
    let summaries = try await liveStep("disposable target preflight list") {
        try await client.torrents()
    }
    var matches: [UUID] = []
    for torrentID in summaries.compactMap(\.torrentID) {
        let detail = try await liveStep("disposable target preflight detail") {
            try await client.torrent(id: torrentID)
        }
        if detail.infoHash?.lowercased() == expectedInfoHash {
            matches.append(torrentID)
        }
    }
    return matches
}

private func waitForLiveTorrent(
    client: TorrentCoreClient,
    id: UUID,
    step: String,
    accepting: (TorrentCoreTorrentDetail) -> Bool
) async throws -> TorrentCoreTorrentDetail {
    for attempt in 1 ... 15 {
        let detail = try await liveStep(step) {
            try await client.torrent(id: id)
        }
        if accepting(detail) {
            return detail
        }
        if attempt < 15 {
            try await Task.sleep(for: .seconds(2))
        }
    }
    throw LiveMutationSafetyError(
        "\(step) did not become true within 30 seconds."
    )
}

private extension Array {
    var only: Element? {
        count == 1 ? self[0] : nil
    }
}

private actor RequestRecorder {
    struct Entry: Sendable {
        var operationID: String
        var method: String
        var path: String?
        var body: String?
    }

    private(set) var entries: [Entry] = []

    func append(_ entry: Entry) {
        entries.append(entry)
    }
}

private struct FixtureTransport: ClientTransport {
    let recorder: RequestRecorder

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let bodyString: String?
        if let body {
            bodyString = try await String(collecting: body, upTo: 1_048_576)
        } else {
            bodyString = nil
        }
        await recorder.append(.init(
            operationID: operationID,
            method: request.method.rawValue,
            path: request.path,
            body: bodyString
        ))

        let fixture = FixturePayloads.response(for: operationID)
        let headers: HTTPFields = [.contentType: "application/json"]
        return (
            HTTPResponse(status: .init(code: fixture.statusCode), headerFields: headers),
            HTTPBody(fixture.body)
        )
    }
}

private struct FailureTransport: ClientTransport {
    enum Failure: Sendable {
        case problem
        case conflict
        case offline
        case interrupted
        case denied
        case timeout
        case cancelled
    }

    let failure: Failure

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        switch failure {
        case .problem:
            let headers: HTTPFields = [.contentType: "application/problem+json"]
            return (
                HTTPResponse(status: .badRequest, headerFields: headers),
                HTTPBody(FixturePayloads.problem)
            )
        case .conflict:
            let headers: HTTPFields = [.contentType: "application/problem+json"]
            return (
                HTTPResponse(status: .conflict, headerFields: headers),
                HTTPBody(FixturePayloads.metadataResetConflict)
            )
        case .offline:
            throw URLError(.cannotConnectToHost)
        case .interrupted:
            throw URLError(.networkConnectionLost)
        case .denied:
            throw URLError(.dataNotAllowed)
        case .timeout:
            throw URLError(.timedOut)
        case .cancelled:
            throw CancellationError()
        }
    }
}

private struct InvalidPayloadTransport: ClientTransport {
    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let headers: HTTPFields = [.contentType: "application/json"]
        return (HTTPResponse(status: .ok, headerFields: headers), HTTPBody("{}"))
    }
}

private enum FixturePayloads {
    static let torrentID = "11111111-2222-3333-4444-555555555555"
    static let serviceInstanceID = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

    static func response(for operationID: String) -> (statusCode: Int, body: String) {
        switch operationID {
        case "Health_Get":
            (200, health)
        case "Host_GetStatus":
            (200, host)
        case "Host_GetDashboardLifecycle":
            (200, lifecycle)
        case "Torrents_GetAll":
            (200, "[\(summary)]")
        case "Torrents_GetById":
            (200, detail)
        case "Categories_GetAll":
            (200, "[\(category)]")
        case "Logs_GetRecent":
            (200, "[]")
        case "History_GetAll":
            (200, "[]")
        case "History_GetFilterOptions":
            (200, historyFilterOptions)
        case "Logs_GetFilterOptions":
            (200, activityLogFilterOptions)
        case "Torrents_GetTrackers":
            (200, trackers)
        case "Parameters_GetAllowedValues":
            (200, allowedValues)
        case "Torrents_Add":
            (201, detail)
        case "Torrents_Pause":
            (200, action(state: "Paused", action: "pause", dataDeleted: false))
        case "Torrents_Resume":
            (200, action(state: "Downloading", action: "resume", dataDeleted: false))
        case "Torrents_Remove":
            (200, action(state: "Removed", action: "remove", dataDeleted: true))
        default:
            (500, "{}")
        }
    }

    static let allowedValues = """
    {
      "torrentStates": ["ResolvingMetadata", "Queued", "Downloading"],
      "logLevels": [{ "value": 0, "name": "Debug" }, { "value": 2, "name": "Warning" }],
      "historyOutcomes": ["Active", "Removed", "Abandoned"],
      "seedingStopModes": [{ "value": "StopImmediately", "label": "Stop immediately" }],
      "completedTorrentCleanupModes": [{ "value": "AfterCompletedMinutes", "label": "After completion delay" }],
      "engineEncryptionModes": [{ "value": "EncryptedPreferred", "label": "Encrypted preferred" }],
      "vpnRecoveryModes": [{ "value": "DirectIspOnly", "label": "Direct ISP only" }]
    }
    """

    static let trackers = """
    [
      {
        "tierNumber": 1,
        "trackerNumber": 1,
        "isActive": true,
        "status": "Ok",
        "canAnnounce": true,
        "canScrape": true,
        "address": "tracker.example.org:6969",
        "timeSinceLastAnnounceSeconds": 94,
        "lastAnnounceSucceeded": true,
        "timeSinceLastScrapeSeconds": null,
        "lastScrapeSucceeded": null
      },
      {
        "tierNumber": 2,
        "trackerNumber": 1,
        "isActive": false,
        "status": "NotContacted",
        "canScrape": false
      }
    ]
    """

    static let health = """
    {
      "apiVersion": 1,
      "serviceName": "TorrentCore.Service",
      "status": "ok",
      "environmentName": "Integration",
      "checkedAtUtc": "2026-07-23T12:00:00Z"
    }
    """

    static let historyFilterOptions = """
    {
      "categoryKeys": ["Movies", "TV"],
      "states": ["Completed", "Downloading"]
    }
    """

    static let activityLogFilterOptions = """
    {
      "categories": ["runtime", "torrent"],
      "eventTypes": ["runtime.operation.slow", "torrent.added"]
    }
    """

    static let host = """
    {
      "apiVersion": 1,
      "serviceName": "TorrentCore.Service",
      "serviceVersion": "1.0.0",
      "serviceBuild": "0123456789abcdef0123456789abcdef01234567",
      "serviceInstanceId": "\(serviceInstanceID)",
      "engineRuntime": "MonoTorrent",
      "engineListenPort": 55123,
      "engineDhtPort": 55123,
      "enginePortForwardingEnabled": true,
      "engineLocalPeerDiscoveryEnabled": true,
      "engineAllowPeerExchange": false,
      "engineEncryptionMode": "EncryptedPreferred",
      "engineMaximumConnections": 200,
      "engineMaximumHalfOpenConnections": 20,
      "engineMaximumDownloadRateBytesPerSecond": 0,
      "engineMaximumUploadRateBytesPerSecond": 0,
      "engineConnectionFailureLogBurstLimit": 10,
      "engineConnectionFailureLogWindowSeconds": 60,
      "maxActiveMetadataResolutions": 2,
      "maxActiveDownloads": 3,
      "availableMetadataResolutionSlots": 1,
      "availableDownloadSlots": 2,
      "resolvingMetadataCount": 1,
      "metadataQueueCount": 0,
      "downloadingCount": 1,
      "downloadQueueCount": 0,
      "seedingCount": 1,
      "pausedCount": 0,
      "completedCount": 2,
      "errorCount": 0,
      "waitingForFileCompletionCount": 0,
      "historyRecordCount": 3,
      "logEntryCount": 120,
      "currentConnectedPeerCount": 8,
      "currentDownloadRateBytesPerSecond": 4096,
      "currentUploadRateBytesPerSecond": 1024,
      "partialFilesEnabled": true,
      "partialFileSuffix": ".!mt",
      "seedingStopMode": "Ratio",
      "seedingStopRatio": 2.0,
      "seedingStopMinutes": 0,
      "completedTorrentCleanupMode": "Never",
      "completedTorrentCleanupMinutes": 0,
      "deleteLogsForCompletedTorrents": false,
      "status": "Ready",
      "environmentName": "Integration",
      "downloadRootPath": "/downloads",
      "torrentCount": 5,
      "supportsMagnetAdds": true,
      "supportsPause": true,
      "supportsResume": true,
      "supportsRemove": true,
      "supportsPersistentStorage": true,
      "supportsMultiHost": false,
      "startupRecoveryCompleted": true,
      "startupRecoveredTorrentCount": 2,
      "startupNormalizedTorrentCount": 1,
      "startupRecoveryCompletedAtUtc": "2026-07-23T11:59:00Z",
      "checkedAtUtc": "2026-07-23T12:00:00Z"
    }
    """

    static let lifecycle = """
    {
      "callbackFailedCount": 0,
      "callbackInvokedCount": 1,
      "callbackTimedOutCount": 0,
      "completedAutoRemovedCount": 0,
      "firstEventAtUtc": "2026-07-23T11:00:00Z",
      "lastEventAtUtc": "2026-07-23T12:00:00Z",
      "metadataRefreshRequestedCount": 1,
      "metadataResetRequestedCount": 0,
      "metadataResolvedCount": 1,
      "metadataRestartRequestedCount": 0,
      "orphanedTorrentLogsDeletedCount": 0,
      "recentEvents": [{
        "category": "Runtime",
        "eventType": "runtime.ready",
        "level": "Information",
        "message": "TorrentCore is ready.",
        "occurredAtUtc": "2026-07-23T12:00:00Z",
        "torrentId": "\(torrentID)"
      }],
      "recoveryCompletedAtUtc": "2026-07-23T11:59:00Z",
      "serviceInstanceId": "\(serviceInstanceID)",
      "startupNormalizedTorrentCount": 1,
      "startupReadyAtUtc": "2026-07-23T11:59:30Z",
      "startupRecoveredTorrentCount": 2,
      "torrentsAddedCount": 4,
      "torrentsRemovedCount": 1
    }
    """

    static let summary = """
    {
      "addedAtUtc": "2026-07-23T10:00:00Z",
      "canPause": true,
      "canMakeNext": false,
      "canHold": false,
      "canReleaseHold": false,
      "canResumeNext": false,
      "canResumeOnHold": false,
      "isQueueHeld": false,
      "isDownloadYielded": true,
      "downloadNoProgressStartedAtUtc": "2026-07-23T10:15:00Z",
      "downloadLastYieldedAtUtc": "2026-07-23T10:30:00Z",
      "canRefreshMetadata": false,
      "canRemove": true,
      "canResume": false,
      "canRetryCompletionCallback": false,
      "canResetMetadataSession": false,
      "resumeUnavailableReason": "Only a paused torrent or one in error can be resumed.",
      "resetMetadataSessionUnavailableReason": "Only a torrent that is resolving metadata can reset its metadata session.",
      "completionCallbackState": "WaitingForFeedback",
      "completionCallbackStateLabel": "Waiting For TVMaze",
      "categoryKey": "tv",
      "connectedPeerCount": 5,
      "downloadRateBytesPerSecond": 4096,
      "downloadedBytes": 524288,
      "name": "Fixture Torrent",
      "progressPercent": 50.0,
      "state": "FutureTorrentState",
      "torrentId": "\(torrentID)",
      "totalBytes": 1048576,
      "trackerCount": 2,
      "uploadRateBytesPerSecond": 512,
      "waitReason": "FutureWaitReason"
    }
    """

    static let detail = """
    {
      "addedAtUtc": "2026-07-23T10:00:00Z",
      "canPause": true,
      "canMakeNext": false,
      "canHold": false,
      "canReleaseHold": false,
      "canResumeNext": false,
      "canResumeOnHold": false,
      "isQueueHeld": false,
      "isDownloadYielded": true,
      "downloadNoProgressStartedAtUtc": "2026-07-23T10:15:00Z",
      "downloadLastYieldedAtUtc": "2026-07-23T10:30:00Z",
      "canRefreshMetadata": false,
      "canRemove": true,
      "canResume": false,
      "canRetryCompletionCallback": false,
      "canResetMetadataSession": true,
      "categoryKey": "tv",
      "connectedPeerCount": 5,
      "downloadRateBytesPerSecond": 4096,
      "downloadedBytes": 524288,
      "infoHash": "ABC",
      "magnetUri": "magnet:?xt=urn:btih:ABC",
      "name": "Fixture Torrent",
      "progressPercent": 50.0,
      "savePath": "/downloads/Fixture Torrent",
      "state": "Downloading",
      "torrentId": "\(torrentID)",
      "totalBytes": 1048576,
      "trackerCount": 2,
      "uploadRateBytesPerSecond": 512
    }
    """

    static let category = """
    {
      "callbackLabel": "TV",
      "displayName": "Television",
      "downloadRootPath": "/downloads/tv",
      "enabled": true,
      "invokeCompletionCallback": true,
      "key": "tv",
      "sortOrder": 10
    }
    """

    static func action(state: String, action: String, dataDeleted: Bool) -> String {
        """
        {
          "action": "\(action)",
          "dataDeleted": \(dataDeleted),
          "processedAtUtc": "2026-07-23T12:00:00Z",
          "state": "\(state)",
          "torrentId": "\(torrentID)"
        }
        """
    }

    static let metadataResetConflict = """
    {
      "title": "TorrentCore request failed.",
      "status": 409,
      "detail": "An automatic metadata reset is already running.",
      "code": "metadata_reset_in_progress",
      "target": "torrentId",
      "traceId": "trace-409"
    }
    """

    static let problem = """
    {
      "type": "https://torrentcore.local/problems/invalid-magnet",
      "title": "Invalid magnet",
      "status": 400,
      "detail": "The magnet URI is invalid.",
      "code": "torrent.invalid_magnet",
      "target": "magnetUri",
      "traceId": "trace-123",
      "errors": {
        "magnetUri": ["A valid magnet URI is required."]
      }
    }
    """
}

private extension String {
    var jsonObject: [String: Any] {
        get throws {
            let object = try JSONSerialization.jsonObject(with: Data(utf8))
            return try #require(object as? [String: Any])
        }
    }
}

@Test
func vpnProviderSwitchesAlwaysSelectExactlyOneProvider() {
    var draft = TorrentCoreRuntimeSettingsUpdate(settings: TorrentCorePreviewFixtures.runtimeSettings)
    #expect(draft.expressVPNSelected)
    #expect(!draft.piaSelected)
    draft.expressVPNSelected = false
    #expect(draft.expressVPNSelected)
    draft.piaSelected = true
    #expect(draft.piaSelected && !draft.expressVPNSelected)
    draft.piaSelected = false
    #expect(draft.piaSelected)
    draft.expressVPNSelected = true
    #expect(draft.expressVPNSelected && !draft.piaSelected)
}

@Test
func nativeRecoveryStatusUsesSelectedProviderAndSupportsOlderServices() throws {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    var generated = try decoder.decode(Components.Schemas.EngineHostStatusDto.self, from: Data(FixturePayloads.host.utf8))
    generated.expressVpnConnectionState = "Connected"
    let legacy = TorrentCoreHostStatus(generated)
    #expect(legacy.vpnRecoveryProvider == "ExpressVPN")
    #expect(legacy.expressVPNConnectionState == "Connected")

    generated.vpnRecoveryProvider = "PIA"
    generated.vpnConnectionState = "Interrupted"
    generated.vpnRecoveryPhase = "WaitingForController"
    generated.vpnRecoveryMessage = "Waiting for PIA"
    generated.vpnLaunchAttemptsMaximum = 0
    let pia = TorrentCoreHostStatus(generated)
    #expect(pia.vpnRecoveryProvider == "PIA")
    #expect(pia.expressVPNConnectionState == "Interrupted")
    #expect(pia.expressVPNRecoveryPhase == "WaitingForController")
    #expect(pia.expressVPNRecoveryMessage == "Waiting for PIA")
    #expect(pia.expressVPNLaunchAttemptsMaximum == 0)
}

@Test
func historyPayloadRejectionMappingPreservesEvidenceAndRejectsIncompleteData() throws {
    let decoder = JSONDecoder()
    let valid = try decoder.decode(Components.Schemas.TorrentPayloadRejectionDto.self, from: Data("""
    {"reason":"MissingVideo","phase":"Notified","offendingFiles":[],"observedFiles":["episode.srt"]}
    """.utf8))
    let row = try TorrentCorePayloadRejection(valid)
    #expect(row.reason == "MissingVideo")
    #expect(row.phase == "Notified")
    #expect(row.observedFiles == ["episode.srt"])
    let invalid = try decoder.decode(Components.Schemas.TorrentPayloadRejectionDto.self, from: Data("""
    {"reason":null,"phase":"Notified","offendingFiles":[],"observedFiles":[]}
    """.utf8))
    #expect(throws: TorrentCoreClientError.self) { try TorrentCorePayloadRejection(invalid) }
}

@Test
func textSizeStepsRunFromSmallerToLargest() {
    #expect(TorrentCoreTextSize.allCases.map(\.title) == ["Smaller", "Standard", "Large", "Larger", "Largest"])
    #expect(TorrentCoreTextSize.allCases.map(\.scale) == [0.9, 1, 1.15, 1.3, 1.5])
    #expect(TorrentCoreTextSize.defaultValue == .standard)
    #expect(TorrentCoreTextSize.standard.bigger == .large)
    #expect(TorrentCoreTextSize.standard.smaller == .smaller)
    #expect(TorrentCoreTextSize.largest.bigger == nil)
    #expect(TorrentCoreTextSize.smaller.smaller == nil)
    #expect(TorrentCoreTextSize(rawValue: "unknown") == nil)
}

@Test
func logDetailsJSONIsIndentedWithTheServiceKeyOrder() {
    let text = #"{"torrentId":"a1","windowStartedAtUtc":"2026-12-06T10:00:00Z","counts":{"zeta":2,"alpha":1},"reasons":[],"empty":{},"list":[1,"x, y {z}"],"quote":"say \"hi\": [ok]"}"#

    let indented = TorrentCoreDisplayFormatter.indentedJSON(text)

    #expect(indented == """
    {
      "torrentId": "a1",
      "windowStartedAtUtc": "2026-12-06T10:00:00Z",
      "counts": {
        "zeta": 2,
        "alpha": 1
      },
      "reasons": [],
      "empty": {},
      "list": [
        1,
        "x, y {z}"
      ],
      "quote": "say \\"hi\\": [ok]"
    }
    """)
}

@Test
func logDetailsThatAreNotJSONAreLeftToShowAsTheyAre() {
    #expect(TorrentCoreDisplayFormatter.indentedJSON("Peer limit reached") == nil)
    #expect(TorrentCoreDisplayFormatter.indentedJSON("{\"open\": ") == nil)
}
