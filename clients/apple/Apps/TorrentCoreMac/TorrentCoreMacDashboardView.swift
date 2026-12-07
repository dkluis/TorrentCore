import AppKit
import SwiftUI
import TorrentCoreAPI
import TorrentCoreFeatures

/// The Dashboard as the Native UI Baseline's (UI-001 slice 11, TUI-007–TUI-011, TUI-034, B-24): attention bars across
/// the top, then stat cards that open their views already filtered, then panels lined up and as wide as the bars.
struct TorrentCoreMacDashboardView: View {
    let session: TorrentCoreFeatureSession
    /// Opens Torrents filtered to one Service torrent state, or with every filter cleared.
    var openTorrents: (_ state: String?) -> Void = { _ in }
    /// Opens Logs for today.
    var openLogsForToday: () -> Void = {}

    private let cardColumns = [GridItem(.adaptive(minimum: 175), spacing: 12, alignment: .top)]
    private let panelColumns = [GridItem(.adaptive(minimum: 340), spacing: 12, alignment: .top)]

    var body: some View {
        Group {
            if let status = session.hostStatus.value {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        TorrentCoreMacPhaseBanner(
                            phase: session.hostStatus.phase,
                            lastSuccessfulAt: session.hostStatus.lastSuccessfulAt
                        )
                        attentionBars(status: status)
                        LazyVGrid(columns: cardColumns, alignment: .leading, spacing: 12) {
                            statCards(status: status)
                        }
                        LazyVGrid(columns: panelColumns, alignment: .leading, spacing: 12) {
                            servicePanel(status: status)
                            vpnConnection(status: status)
                            capacityPanel(status: status)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("dashboard.content")
            } else {
                emptyState
            }
        }
        .torrentCoreRefreshWhileVisible(
            session: session,
            context: .dashboard
        )
    }

    // MARK: - Attention bars

    /// Shown only when something needs the operator; the sentences are the Service's own (A-03).
    @ViewBuilder
    private func attentionBars(status: TorrentCoreHostStatus) -> some View {
        let processingPaused = status.torrentProcessingAvailable == false
        let recoveryMessage = status.expressVPNRecoveryMessage.flatMap { $0.isEmpty ? nil : $0 }
        if processingPaused || recoveryMessage != nil || status.errorCount > 0 {
            VStack(spacing: 12) {
                if processingPaused, let message = status.torrentProcessingMessage {
                    TorrentCoreMacAttentionBar(
                        message: message,
                        systemImage: "pause.circle",
                        color: TorrentCoreMacTheme.warning,
                        help: "Open Logs for today",
                        action: openLogsForToday
                    )
                    .accessibilityIdentifier("dashboard.bar.processingPaused")
                }
                if let recoveryMessage {
                    TorrentCoreMacAttentionBar(
                        message: recoveryMessage,
                        systemImage: "exclamationmark.triangle",
                        color: TorrentCoreMacTheme.warning,
                        help: "Open Logs for today",
                        action: openLogsForToday
                    )
                    .accessibilityIdentifier("dashboard.bar.vpnRecovery")
                }
                if status.errorCount > 0 {
                    TorrentCoreMacAttentionBar(
                        message: status.errorCount == 1
                            ? "1 torrent in Error"
                            : "\(status.errorCount.formatted()) torrents in Error",
                        systemImage: "xmark.octagon",
                        color: TorrentCoreMacTheme.error,
                        help: "Open Torrents in Error",
                        action: { openTorrents("Error") }
                    )
                    .accessibilityIdentifier("dashboard.bar.errors")
                }
            }
        }
    }

    // MARK: - Stat cards

    /// Each count is the Service's own count of one torrent state, so a card opens exactly its rows.
    @ViewBuilder
    private func statCards(status: TorrentCoreHostStatus) -> some View {
        TorrentCoreMacStatCard(
            title: "Download",
            value: TorrentCoreDisplayFormatter.rate(status.currentDownloadRateBytesPerSecond),
            detail: "Open Torrents",
            systemImage: "arrow.down",
            action: { openTorrents("Downloading") }
        )
        TorrentCoreMacStatCard(
            title: "Upload",
            value: TorrentCoreDisplayFormatter.rate(status.currentUploadRateBytesPerSecond),
            detail: "Open Torrents",
            systemImage: "arrow.up",
            action: { openTorrents("Seeding") }
        )
        TorrentCoreMacStatCard(
            title: "Connected Peers",
            value: status.currentConnectedPeerCount.formatted(),
            detail: "Open Torrents",
            systemImage: "person.2",
            action: { openTorrents(nil) }
        )
        TorrentCoreMacStatCard(
            title: "Total Torrents",
            value: status.torrentCount.formatted(),
            detail: "Open Torrents",
            systemImage: "arrow.down.circle",
            action: { openTorrents(nil) }
        )
        stateCard("Resolving Metadata", status.resolvingMetadataCount, state: "ResolvingMetadata")
        stateCard("Queued", status.metadataQueueCount + status.downloadQueueCount, state: "Queued")
        stateCard("Downloading", status.downloadingCount, state: "Downloading")
        stateCard(
            "Waiting For File Completion",
            status.waitingForFileCompletionCount,
            state: "WaitingForFileCompletion"
        )
        stateCard("Seeding", status.seedingCount, state: "Seeding")
        stateCard("Paused", status.pausedCount, state: "Paused")
        stateCard("Completed", status.completedCount, state: "Completed")
        stateCard("Errors", status.errorCount, state: "Error")
        TorrentCoreMacStatCard(
            title: "Logs",
            value: "Today",
            detail: "Open Logs for today",
            systemImage: "doc.text",
            action: openLogsForToday
        )
        TorrentCoreMacTableRowsCard(rows: [
            ("Torrents", status.torrentCount),
            ("History", status.historyRecordCount),
            ("Logs", status.logEntryCount),
        ])
    }

    private func stateCard(_ title: String, _ count: Int, state: String) -> some View {
        TorrentCoreMacStatCard(
            title: title,
            value: count.formatted(),
            detail: "Open Torrents",
            action: { openTorrents(state) }
        )
    }

    // MARK: - Panels

    private func servicePanel(status: TorrentCoreHostStatus) -> some View {
        TorrentCoreMacDashboardPanel(title: "Service") {
            TorrentCoreMacDashboardRows(rows: [
                ("Service", status.serviceName ?? "TorrentCore.Service"),
                ("Version", status.serviceVersion ?? TorrentCoreDisplayFormatter.missing),
                ("Build", shortBuild(status.serviceBuild)),
                ("Native UI Version", Self.nativeVersion),
                ("Native UI Build", Self.nativeBuild),
                ("Engine", status.engineRuntime ?? TorrentCoreDisplayFormatter.missing),
                ("Environment", status.environmentName ?? TorrentCoreDisplayFormatter.missing),
                ("Instance", status.serviceInstanceID?.uuidString ?? TorrentCoreDisplayFormatter.missing),
                ("Status", TorrentCoreDisplayFormatter.splitIdentifier(status.status.rawValue)),
                ("Checked", TorrentCoreDisplayFormatter.timestamp(status.checkedAt)),
            ])
        }
        .accessibilityIdentifier("dashboard.panel.service")
    }

    /// This app's own version and build (operator, 2026-12-07).
    private static var nativeVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? TorrentCoreDisplayFormatter.missing
    }

    private static var nativeBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? TorrentCoreDisplayFormatter.missing
    }

    private func shortBuild(_ build: String?) -> String {
        guard let build, !build.isEmpty else {
            return TorrentCoreDisplayFormatter.missing
        }
        return String(build.prefix(12))
    }

    private func vpnConnection(status: TorrentCoreHostStatus) -> some View {
        TorrentCoreMacDashboardPanel(title: "VPN Connection") {
            TorrentCoreMacDashboardRows(rows: [
                ("Validation", validationDescription(status.vpnValidationEnabled)),
                ("Connection", displayIdentifier(status.vpnConnectionPhase)),
                ("Torrent Processing", processingDescription(status.torrentProcessingAvailable)),
                ("Reason", displayIdentifier(status.vpnConnectionReason)),
                ("Current Public IPv4", status.vpnObservedPublicIPv4 ?? TorrentCoreDisplayFormatter.missing),
                ("Last Check", TorrentCoreDisplayFormatter.timestamp(status.vpnLastCheckAt)),
                ("Last Successful Check", TorrentCoreDisplayFormatter.timestamp(status.vpnLastSuccessAt)),
                ("Next Automatic Retry", TorrentCoreDisplayFormatter.timestamp(status.vpnNextAutomaticRetryAt)),
                ("Ready Check Interval", intervalDescription(status.vpnReadyCheckIntervalSeconds)),
                ("Paused Check Interval", intervalDescription(status.vpnDegradedCheckIntervalSeconds)),
                ("VPN Recovery Mode", displayIdentifier(status.expressVPNRecoveryMode)),
                ("Recovery Phase", displayIdentifier(status.expressVPNRecoveryPhase)),
                (
                    "\(status.vpnRecoveryProvider ?? "ExpressVPN") Controller",
                    displayIdentifier(status.expressVPNConnectionState)
                ),
                (
                    "Reconnect Attempts",
                    attemptDescription(
                        used: status.expressVPNReconnectAttemptsUsed,
                        maximum: status.expressVPNReconnectAttemptsMaximum
                    )
                ),
                (
                    "Launch Attempts",
                    status.vpnRecoveryProvider == "PIA" ? "Not used" : attemptDescription(
                        used: status.expressVPNLaunchAttemptsUsed,
                        maximum: status.expressVPNLaunchAttemptsMaximum
                    )
                ),
                ("Next Provider Action", TorrentCoreDisplayFormatter.timestamp(status.expressVPNNextActionAt)),
                ("Last Provider Action", TorrentCoreDisplayFormatter.timestamp(status.expressVPNLastActionAt)),
                ("Last Provider Outcome", displayIdentifier(status.expressVPNLastActionOutcome)),
            ])
            // The Service always sends this sentence (UI-001 A-03); while processing is paused it is an attention
            // bar instead.
            if status.torrentProcessingAvailable != false, let processingMessage = status.torrentProcessingMessage {
                Text(processingMessage)
                    .torrentCoreFont(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("dashboard.panel.vpn")
    }

    private func capacityPanel(status: TorrentCoreHostStatus) -> some View {
        TorrentCoreMacDashboardPanel(title: "Capacity & Startup Recovery") {
            TorrentCoreMacDashboardRows(rows: [
                ("Download Slots", "\(status.availableDownloadSlots) of \(status.maxActiveDownloads) available"),
                (
                    "Metadata Slots",
                    "\(status.availableMetadataResolutionSlots) of \(status.maxActiveMetadataResolutions) available"
                ),
                ("Recovery", status.startupRecoveryCompleted ? "Completed" : "In progress"),
                ("Recovered", status.startupRecoveredTorrentCount.formatted()),
                ("Normalized", status.startupNormalizedTorrentCount.formatted()),
                ("Completed At", TorrentCoreDisplayFormatter.timestamp(status.startupRecoveryCompletedAt)),
            ])
        }
        .accessibilityIdentifier("dashboard.panel.capacity")
    }

    private func displayIdentifier(_ value: String?) -> String {
        guard let value, !value.isEmpty else {
            return TorrentCoreDisplayFormatter.missing
        }
        return TorrentCoreDisplayFormatter.splitIdentifier(value)
    }

    private func intervalDescription(_ seconds: Int?) -> String {
        guard let seconds else {
            return TorrentCoreDisplayFormatter.missing
        }
        return "\(seconds.formatted()) seconds"
    }

    private func attemptDescription(used: Int?, maximum: Int?) -> String {
        guard let used, let maximum else {
            return TorrentCoreDisplayFormatter.missing
        }
        return "\(used) of \(maximum)"
    }

    private func validationDescription(_ enabled: Bool?) -> String {
        guard let enabled else {
            return TorrentCoreDisplayFormatter.missing
        }
        return enabled ? "Enabled" : "Disabled"
    }

    private func processingDescription(_ available: Bool?) -> String {
        guard let available else {
            return TorrentCoreDisplayFormatter.missing
        }
        return available ? "Active" : "Paused"
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(emptyTitle, systemImage: emptySystemImage)
        } description: {
            Text(emptyMessage)
        } actions: {
            if case .loading = session.hostStatus.phase {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .accessibilityIdentifier("dashboard.empty")
    }

    private var emptyTitle: String {
        if case .loading = session.hostStatus.phase {
            return "Loading Dashboard"
        }
        return switch session.connectionState {
        case .noProfile:
            "No TorrentCore Connection"
        case .offline:
            "TorrentCore Offline"
        case .connecting:
            "Connecting"
        case .notConnected, .connected:
            "Dashboard Unavailable"
        }
    }

    private var emptySystemImage: String {
        if case .loading = session.hostStatus.phase {
            return "arrow.trianglehead.2.clockwise"
        }
        return switch session.connectionState {
        case .offline:
            "network.slash"
        case .connecting:
            "arrow.trianglehead.2.clockwise"
        case .noProfile, .notConnected, .connected:
            "gauge.with.dots.needle.50percent"
        }
    }

    private var emptyMessage: String {
        if case .loading = session.hostStatus.phase {
            return "Requesting current dashboard information from TorrentCore."
        }
        return switch session.connectionState {
        case .noProfile:
            "Create or select a connection before opening the dashboard."
        case let .offline(_, _, message):
            message
        case .connecting:
            "Checking TorrentCore.Service…"
        case .notConnected:
            "Refresh to connect to the selected TorrentCore installation."
        case .connected:
            "TorrentCore did not return dashboard information."
        }
    }
}

// MARK: - Dashboard pieces (UI-001 slice 11, as TVMaze's Dashboard)

/// A full-width bar for something that needs the operator; it opens the related view.
private struct TorrentCoreMacAttentionBar: View {
    let message: String
    let systemImage: String
    let color: Color
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .torrentCoreFont(.title2)
                    .foregroundStyle(color)
                Text(message)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// A stat card: a one-line orange header one text size up, the value, and where the card leads.
private struct TorrentCoreMacStatCard: View {
    let title: String
    let value: String
    let detail: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(title.uppercased())
                        .torrentCoreFont(.caption, weight: .bold)
                        .foregroundStyle(TorrentCoreMacTheme.accent)
                        .lineLimit(1)
                        .help(title)
                    Spacer(minLength: 4)
                    if let systemImage {
                        Image(systemName: systemImage)
                            .foregroundStyle(TorrentCoreMacTheme.accent)
                    }
                }
                Text(value)
                    .torrentCoreFont(.title2, weight: .bold)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(detail)
                    .torrentCoreFont(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dashboard.card.\(title)")
    }
}

/// The row counts of the Torrents, History, and Logs tables; it covers three views, so it opens none (operator,
/// 2026-12-07).
private struct TorrentCoreMacTableRowsCard: View {
    let rows: [(label: String, count: Int)]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("TABLE ROWS")
                .torrentCoreFont(.caption, weight: .bold)
                .foregroundStyle(TorrentCoreMacTheme.accent)
                .lineLimit(1)
            ForEach(rows, id: \.label) { row in
                HStack {
                    Text(row.label)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(row.count.formatted())
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                .torrentCoreFont(.footnote)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dashboard.card.tableRows")
    }
}

/// A titled panel, as wide as its grid column and lined up at the top of its row.
private struct TorrentCoreMacDashboardPanel<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8, content: content)
                .padding(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(title)
                .torrentCoreFont(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// Label on the left, value on the right, a thin line between rows (TVMaze's panel rows).
private struct TorrentCoreMacDashboardRows: View {
    let rows: [(label: String, value: String)]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(row.label)
                        .fontWeight(.semibold)
                        .foregroundStyle(TorrentCoreMacTheme.accent)
                    Spacer(minLength: 8)
                    Text(row.value)
                        .fontWeight(.semibold)
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }
                .torrentCoreFont(.subheadline)
                .padding(.vertical, 6)
                if index < rows.count - 1 {
                    Divider()
                }
            }
        }
    }
}
