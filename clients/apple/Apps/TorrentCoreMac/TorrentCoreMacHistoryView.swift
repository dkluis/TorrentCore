import AppKit
import Foundation
import SwiftUI
import TorrentCoreAPI
import TorrentCoreFeatures

private enum TorrentCoreMacMagnetCopyStatus {
    case idle
    case copied
    case failed

    var label: String {
        switch self {
        case .idle:
            "Copy Magnet"
        case .copied:
            "Copied"
        case .failed:
            "Copy Failed"
        }
    }

    var systemImage: String {
        switch self {
        case .idle:
            "doc.on.doc"
        case .copied:
            "checkmark"
        case .failed:
            "exclamationmark.triangle"
        }
    }
}

private struct TorrentCoreMacHistoryTableItem: Identifiable {
    let summary: TorrentCoreHistorySummary

    var id: String { summary.id }
    var lastUpdated: Date { summary.lastUpdatedAt }
    var name: String { summary.name ?? "Unnamed Torrent" }
    var category: String { TorrentCoreDisplayFormatter.category(summary.categoryKey) }
    var state: String { TorrentCoreDisplayFormatter.operatorValue(summary.latestTorrentState) }
    var outcome: String { TorrentCoreDisplayFormatter.codeWords(summary.outcome.rawValue) }
    var progress: Double { summary.latestProgressPercent }
    var downloaded: Int64 { summary.latestDownloadedBytes }
    var total: Int64 { summary.latestTotalBytes ?? -1 }
    var callback: String {
        TorrentCoreDisplayFormatter.operatorValue(summary.latestCallbackStatusLabel)
    }
    var removed: Date { summary.removedAt ?? .distantPast }
    var removalReason: String {
        TorrentCoreDisplayFormatter.codeWords(summary.removalReason)
    }
    var callbackFinalResult: String { summary.completionCallbackFinalResult ?? "" }
    var dataDeleted: Int { summary.dataDeleted ? 1 : 0 }
    var downloadCompleted: Date { summary.downloadCompletedAt ?? .distantPast }
    var downloadRootPath: String { summary.downloadRootPath ?? "" }
    var downloadStarted: Date { summary.downloadStartedAt ?? .distantPast }
    var infoHash: String { summary.infoHash ?? "" }
    var lastActivity: Date { summary.lastActivityAt ?? .distantPast }
    var connectedPeers: Int { summary.latestConnectedPeerCount }
    var downloadRate: Int64 { summary.latestDownloadRateBytesPerSecond }
    var errorMessage: String { summary.latestErrorMessage ?? "" }
    var trackerCount: Int { summary.latestTrackerCount }
    var uploadRate: Int64 { summary.latestUploadRateBytesPerSecond }
    var uploaded: Int64 { summary.latestUploadedBytes }
    var waitReason: String {
        summary.latestWaitReason.map {
            TorrentCoreDisplayFormatter.waitReason(TorrentCoreWaitReason(rawValue: $0))
        } ?? ""
    }
    var metadataResolved: Date { summary.metadataResolvedAt ?? .distantPast }
    var removalKind: String {
        summary.removalKind.map { TorrentCoreDisplayFormatter.codeWords($0.rawValue) } ?? ""
    }
    var removedByCleanup: Int { summary.removedByCleanupPolicy ? 1 : 0 }
    var seedingStarted: Date { summary.seedingStartedAt ?? .distantPast }
    var submitted: Date { summary.submittedAt }
    var torrentID: String { summary.torrentID?.uuidString ?? "" }
    var rejectionReason: String { summary.payloadRejection?.reason ?? "" }
    var rejectionPhase: String { summary.payloadRejection?.phase ?? "" }
}

enum TorrentCoreMacHistorySortField: String, CaseIterable, Codable, Identifiable {
    case lastUpdated
    case name
    case category
    case state
    case outcome
    case progress
    case downloaded
    case total
    case callback
    case removed
    case removalReason
    case callbackFinalResult
    case dataDeleted
    case downloadCompleted
    case downloadRootPath
    case downloadStarted
    case infoHash
    case lastActivity
    case connectedPeers
    case downloadRate
    case errorMessage
    case trackerCount
    case uploadRate
    case uploaded
    case waitReason
    case metadataResolved
    case removalKind
    case removedByCleanup
    case seedingStarted
    case submitted
    case torrentID
    case rejectionReason, rejectionPhase

    var id: Self { self }

    var title: String {
        switch self {
        case .lastUpdated: "Last Updated"
        case .name: "Name"
        case .category: "Category"
        case .state: "State"
        case .outcome: "Outcome"
        case .progress: "Progress"
        case .downloaded: "Downloaded"
        case .total: "Total"
        case .callback: "Callback"
        case .removed: "Removed"
        case .removalReason: "Removal Reason"
        case .callbackFinalResult: "Callback Final Result"
        case .dataDeleted: "Data Deleted"
        case .downloadCompleted: "Download Completed"
        case .downloadRootPath: "Download Root Path"
        case .downloadStarted: "Download Started"
        case .infoHash: "Info Hash"
        case .lastActivity: "Last Activity"
        case .connectedPeers: "Connected Peers"
        case .downloadRate: "Download Rate"
        case .errorMessage: "Error Message"
        case .trackerCount: "Tracker Count"
        case .uploadRate: "Upload Rate"
        case .uploaded: "Uploaded"
        case .waitReason: "Wait Reason"
        case .metadataResolved: "Metadata Resolved"
        case .removalKind: "Removal Kind"
        case .removedByCleanup: "Removed by Cleanup"
        case .seedingStarted: "Seeding Started"
        case .submitted: "Submitted"
        case .rejectionReason: "Rejection Reason"
        case .rejectionPhase: "Rejection Phase"
        case .torrentID: "Torrent ID"
        }
    }

    fileprivate func comparator(descending: Bool) -> KeyPathComparator<TorrentCoreMacHistoryTableItem> {
        let order: SortOrder = descending ? .reverse : .forward
        return switch self {
        case .lastUpdated:
            KeyPathComparator(\.lastUpdated, order: order)
        case .name:
            KeyPathComparator(\.name, comparator: .localizedStandard, order: order)
        case .category:
            KeyPathComparator(\.category, comparator: .localizedStandard, order: order)
        case .state:
            KeyPathComparator(\.state, comparator: .localizedStandard, order: order)
        case .outcome:
            KeyPathComparator(\.outcome, comparator: .localizedStandard, order: order)
        case .progress:
            KeyPathComparator(\.progress, order: order)
        case .downloaded:
            KeyPathComparator(\.downloaded, order: order)
        case .total:
            KeyPathComparator(\.total, order: order)
        case .callback:
            KeyPathComparator(\.callback, comparator: .localizedStandard, order: order)
        case .removed:
            KeyPathComparator(\.removed, order: order)
        case .removalReason:
            KeyPathComparator(\.removalReason, comparator: .localizedStandard, order: order)
        case .callbackFinalResult:
            KeyPathComparator(\.callbackFinalResult, comparator: .localizedStandard, order: order)
        case .dataDeleted:
            KeyPathComparator(\.dataDeleted, order: order)
        case .downloadCompleted:
            KeyPathComparator(\.downloadCompleted, order: order)
        case .downloadRootPath:
            KeyPathComparator(\.downloadRootPath, comparator: .localizedStandard, order: order)
        case .downloadStarted:
            KeyPathComparator(\.downloadStarted, order: order)
        case .infoHash:
            KeyPathComparator(\.infoHash, comparator: .localizedStandard, order: order)
        case .lastActivity:
            KeyPathComparator(\.lastActivity, order: order)
        case .connectedPeers:
            KeyPathComparator(\.connectedPeers, order: order)
        case .downloadRate:
            KeyPathComparator(\.downloadRate, order: order)
        case .errorMessage:
            KeyPathComparator(\.errorMessage, comparator: .localizedStandard, order: order)
        case .trackerCount:
            KeyPathComparator(\.trackerCount, order: order)
        case .uploadRate:
            KeyPathComparator(\.uploadRate, order: order)
        case .uploaded:
            KeyPathComparator(\.uploaded, order: order)
        case .waitReason:
            KeyPathComparator(\.waitReason, comparator: .localizedStandard, order: order)
        case .metadataResolved:
            KeyPathComparator(\.metadataResolved, order: order)
        case .removalKind:
            KeyPathComparator(\.removalKind, comparator: .localizedStandard, order: order)
        case .removedByCleanup:
            KeyPathComparator(\.removedByCleanup, order: order)
        case .seedingStarted:
            KeyPathComparator(\.seedingStarted, order: order)
        case .submitted:
            KeyPathComparator(\.submitted, order: order)
        case .rejectionReason:
            KeyPathComparator(\.rejectionReason, comparator: .localizedStandard, order: order)
        case .rejectionPhase:
            KeyPathComparator(\.rejectionPhase, comparator: .localizedStandard, order: order)
        case .torrentID:
            KeyPathComparator(\.torrentID, comparator: .localizedStandard, order: order)
        }
    }

    fileprivate static func field(
        for keyPath: PartialKeyPath<TorrentCoreMacHistoryTableItem>
    ) -> Self? {
        switch keyPath {
        case \TorrentCoreMacHistoryTableItem.lastUpdated: .lastUpdated
        case \TorrentCoreMacHistoryTableItem.name: .name
        case \TorrentCoreMacHistoryTableItem.category: .category
        case \TorrentCoreMacHistoryTableItem.state: .state
        case \TorrentCoreMacHistoryTableItem.outcome: .outcome
        case \TorrentCoreMacHistoryTableItem.progress: .progress
        case \TorrentCoreMacHistoryTableItem.downloaded: .downloaded
        case \TorrentCoreMacHistoryTableItem.total: .total
        case \TorrentCoreMacHistoryTableItem.callback: .callback
        case \TorrentCoreMacHistoryTableItem.removed: .removed
        case \TorrentCoreMacHistoryTableItem.removalReason: .removalReason
        case \TorrentCoreMacHistoryTableItem.callbackFinalResult: .callbackFinalResult
        case \TorrentCoreMacHistoryTableItem.dataDeleted: .dataDeleted
        case \TorrentCoreMacHistoryTableItem.downloadCompleted: .downloadCompleted
        case \TorrentCoreMacHistoryTableItem.downloadRootPath: .downloadRootPath
        case \TorrentCoreMacHistoryTableItem.downloadStarted: .downloadStarted
        case \TorrentCoreMacHistoryTableItem.infoHash: .infoHash
        case \TorrentCoreMacHistoryTableItem.lastActivity: .lastActivity
        case \TorrentCoreMacHistoryTableItem.connectedPeers: .connectedPeers
        case \TorrentCoreMacHistoryTableItem.downloadRate: .downloadRate
        case \TorrentCoreMacHistoryTableItem.errorMessage: .errorMessage
        case \TorrentCoreMacHistoryTableItem.trackerCount: .trackerCount
        case \TorrentCoreMacHistoryTableItem.uploadRate: .uploadRate
        case \TorrentCoreMacHistoryTableItem.uploaded: .uploaded
        case \TorrentCoreMacHistoryTableItem.waitReason: .waitReason
        case \TorrentCoreMacHistoryTableItem.metadataResolved: .metadataResolved
        case \TorrentCoreMacHistoryTableItem.removalKind: .removalKind
        case \TorrentCoreMacHistoryTableItem.removedByCleanup: .removedByCleanup
        case \TorrentCoreMacHistoryTableItem.seedingStarted: .seedingStarted
        case \TorrentCoreMacHistoryTableItem.submitted: .submitted
        case \TorrentCoreMacHistoryTableItem.rejectionReason: .rejectionReason
        case \TorrentCoreMacHistoryTableItem.rejectionPhase: .rejectionPhase
        case \TorrentCoreMacHistoryTableItem.torrentID: .torrentID
        default: nil
        }
    }
}

private enum TorrentCoreMacHistoryColumn: String, CaseIterable, Identifiable, TorrentCoreMacTableColumn {
    case lastUpdated, name, category, state, outcome, progress, downloaded, total, callback
    case removed, removalReason, callbackFinalResult, dataDeleted, downloadCompleted
    case downloadRootPath, downloadStarted, infoHash, lastActivity, connectedPeers
    case downloadRate, errorMessage, trackerCount, uploadRate, uploaded, waitReason
    case metadataResolved, removalKind, removedByCleanup, seedingStarted, submitted, torrentID
    case rejectionReason, rejectionPhase

    var id: String { rawValue }
    var title: String { TorrentCoreMacHistorySortField(rawValue: rawValue)?.title ?? rawValue }
    var canHide: Bool { self != .name }
    var isDefaultVisible: Bool {
        switch self {
        case .lastUpdated, .name, .category, .state, .outcome, .progress,
             .downloaded, .total, .callback, .removed, .removalReason:
            true
        default:
            false
        }
    }
}

/// History's filters (UI-001 slice 6). The shell holds the applied filters; Search copies the edited fields into
/// them. The list loads every matching row (TUI-030).
struct TorrentCoreMacHistoryFilters: TorrentCoreMacSavedFilters {
    static let storageKey = "TorrentCore.Mac.History.Filters.v1"

    var torrentName = ""
    var categoryKey = ""
    var state = ""
    var outcome = ""
    var rejectionReason = ""
    var torrentID = ""
    var range = TorrentCoreMacDateTimeRange()

    /// Reset Filters: today, from `00:00:00` to `23:59:59`.
    static func defaultFilters() -> Self { .init(range: .today()) }

    static func unsaved(defaults: UserDefaults) -> Self { defaultFilters() }

    var trimmedTorrentID: String { torrentID.trimmingCharacters(in: .whitespacesAndNewlines) }

    var isTorrentIDValid: Bool { trimmedTorrentID.isEmpty || UUID(uuidString: trimmedTorrentID) != nil }

    var query: TorrentCoreHistoryQuery {
        TorrentCoreHistoryQuery(
            torrentID: UUID(uuidString: trimmedTorrentID),
            torrentName: torrentName.nilIfBlank,
            rejectionReason: rejectionReason.nilIfBlank,
            categoryKey: categoryKey.nilIfBlank,
            state: state.nilIfBlank,
            outcome: outcome.isEmpty ? nil : TorrentCoreHistoryOutcome(rawValue: outcome),
            fromUTC: range.fromBound(),
            toUTC: range.toBound()
        )
    }
}

struct TorrentCoreMacHistoryView: View {
    @Environment(\.torrentCoreTextScale) private var textScale

    let session: TorrentCoreFeatureSession
    @Binding var filters: TorrentCoreMacHistoryFilters
    @Binding var pageIndex: Int
    @Binding var selectedTorrentID: UUID?
    @Binding var isInspectorPresented: Bool
    let contextChanged: () -> Void
    let showTorrent: (UUID) -> Void
    let showLogs: (UUID) -> Void

    @AppStorage("TorrentCore.Mac.History.PageSize.v1")
    private var storedPageSize = TorrentCoreMacTableSupport.defaultPageSize
    @AppStorage("TorrentCore.Mac.History.Sort.v4") private var storedSort = ""
    @AppStorage("TorrentCore.Mac.History.Columns.v1")
    private var columnCustomization =
        TableColumnCustomization<TorrentCoreMacHistoryTableItem>()
    @AppStorage("TorrentCore.Mac.History.OverlayWidth.v1") private var overlayWidth = 400.0

    /// The fields as edited; Search applies them.
    @State private var draft: TorrentCoreMacHistoryFilters
    @State private var selectedHistoryKey: String?
    @State private var sortDescriptors: [
        TorrentCoreMacSortDescriptor<TorrentCoreMacHistorySortField>
    ]
    @State private var notice: TorrentCoreMacNotice?
    @State private var magnetCopyStatus = TorrentCoreMacMagnetCopyStatus.idle
    @State private var magnetCopyResetTask: Task<Void, Never>?

    init(
        session: TorrentCoreFeatureSession,
        filters: Binding<TorrentCoreMacHistoryFilters>,
        pageIndex: Binding<Int>,
        selectedTorrentID: Binding<UUID?>,
        isInspectorPresented: Binding<Bool>,
        contextChanged: @escaping () -> Void,
        showTorrent: @escaping (UUID) -> Void,
        showLogs: @escaping (UUID) -> Void
    ) {
        self.session = session
        _filters = filters
        _pageIndex = pageIndex
        _selectedTorrentID = selectedTorrentID
        _isInspectorPresented = isInspectorPresented
        self.contextChanged = contextChanged
        self.showTorrent = showTorrent
        self.showLogs = showLogs

        _draft = State(initialValue: filters.wrappedValue)
        _selectedHistoryKey = State(
            initialValue: isInspectorPresented.wrappedValue
                ? selectedTorrentID.wrappedValue?.uuidString
                : nil
        )
        let defaults = UserDefaults.standard
        let stored = defaults.string(
            forKey: "TorrentCore.Mac.History.Sort.v4"
        ) ?? ""
        let storedField = defaults.string(
            forKey: "TorrentCore.Mac.History.Sort.v3"
        )
        let field = TorrentCoreMacHistorySortField(rawValue: storedField ?? "")
            ?? .lastUpdated
        let descending = defaults.object(
            forKey: "TorrentCore.Mac.History.SortDescending.v1"
        ) as? Bool ?? true
        _sortDescriptors = State(
            initialValue: TorrentCoreMacSortStorage.decode(
                stored,
                as: TorrentCoreMacHistorySortField.self
            ) ?? [.init(field: field, descending: descending)]
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()

            TorrentCoreMacPhaseBanner(
                phase: session.history.phase,
                lastSuccessfulAt: session.history.lastSuccessfulAt
            )
            .padding(.horizontal, 12)
            .padding(.top, 8)

            abandonmentSummary

            if session.history.value == nil {
                ContentUnavailableView {
                    Label(unavailableTitle, systemImage: unavailableSystemImage)
                } description: {
                    Text(unavailableMessage)
                } actions: {
                    if case .loading = session.history.phase {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            } else if sortedItems.isEmpty {
                TorrentCoreMacEmptyResults(
                    items: "History Records",
                    form: hasAppliedFilters ? .noMatches : .noRecords,
                    accessibilityIdentifier: "history.empty"
                )
            } else {
                historyTable
                Divider()
                paginationBar
            }
        }
        .toolbar {
            ToolbarItem { sortButton }
            ToolbarItem { columnsMenu }
            ToolbarItem { exportMenu }
        }
        .torrentCoreTrailingOverlay(
            isPresented: isInspectorPresented,
            width: $overlayWidth
        ) {
            historyInspector
        }
        .torrentCoreToast(notice: $notice)
        .onChange(of: selectedHistoryKey) { _, key in
            magnetCopyResetTask?.cancel()
            magnetCopyStatus = .idle
            selectedTorrentID = sortedItems.first(where: { $0.id == key })?.summary.torrentID
            isInspectorPresented = selectedTorrentID != nil
            contextChanged()
        }
        .onChange(of: isInspectorPresented) { _, _ in
            contextChanged()
        }
        .onAppear {
            if storedSort.isEmpty {
                storedSort = TorrentCoreMacSortStorage.encode(sortDescriptors)
            }
            if !TorrentCoreMacTableSupport.pageSizes.contains(storedPageSize) {
                storedPageSize = TorrentCoreMacTableSupport.defaultPageSize
            }
            overlayWidth = TorrentCoreMacTableSupport.clampedOverlayWidth(overlayWidth)
            clampPageAndReconcileSelection()
        }
        .onChange(of: pageIndex) { _, _ in
            reconcileSelectionWithCurrentPage()
        }
        .onChange(of: session.history.value) { _, _ in
            clampPageAndReconcileSelection()
        }
        .onChange(of: sortDescriptors) { _, descriptors in
            storedSort = TorrentCoreMacSortStorage.encode(descriptors)
            pageIndex = 0
            reconcileSelectionWithCurrentPage()
        }
        .onDisappear {
            magnetCopyResetTask?.cancel()
        }
        .task(id: session.activeProfile?.id) {
            await session.refreshHistoryFilterOptions()
        }
        .torrentCoreRefreshWhileVisible(
            session: session,
            context: refreshContext
        )
        .allowsHitTesting(!isTorrentProcessingPaused)
        .overlay {
            if isTorrentProcessingPaused, let hostStatus = session.hostStatus.value {
                TorrentCoreMacProcessingPausedOverlay(hostStatus: hostStatus)
            }
        }
    }

    private var isTorrentProcessingPaused: Bool {
        session.hostStatus.value?.torrentProcessingAvailable == false
    }

    private var refreshContext: TorrentCoreFeatureContext {
        .history(
            query: query,
            selectedTorrentID: isInspectorPresented ? selectedTorrentID : nil
        )
    }

    /// Labels above the fields; Search · Clear Filters · Reset Filters right after the last field (B-09).
    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                TorrentCoreMacFilterField(title: "Torrent Name", help: TorrentCoreHelpCatalog.History.torrentName) {
                    TextField("Torrent name", text: $draft.torrentName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 180)
                }
                TorrentCoreMacFilterField(title: "Category", help: TorrentCoreHelpCatalog.History.category) {
                    Picker("Category", selection: $draft.categoryKey) {
                        Text("All Categories").tag("")
                        ForEach(historyCategoryOptions, id: \.self) {
                            Text($0).tag($0)
                        }
                    }
                    .labelsHidden()
                    // Sized to its content so the value fits at every text size (UI-001 slice 4).
                    .fixedSize()
                }
                TorrentCoreMacFilterField(title: "State", help: TorrentCoreHelpCatalog.History.state) {
                    Picker("State", selection: $draft.state) {
                        Text("All States").tag("")
                        ForEach(historyStateOptions, id: \.self) {
                            Text(TorrentCoreDisplayFormatter.splitIdentifier($0)).tag($0)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                TorrentCoreMacFilterField(title: "Outcome", help: TorrentCoreHelpCatalog.History.outcome) {
                    Picker("Outcome", selection: $draft.outcome) {
                        Text("All Outcomes").tag("")
                        // The Service sends the outcomes (UI-001 A-01); Native keeps no list of its own.
                        ForEach(session.allowedValues.value?.historyOutcomes ?? [], id: \.self) { outcome in
                            Text(TorrentCoreDisplayFormatter.codeWords(outcome)).tag(outcome)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                TorrentCoreMacFilterField(
                    title: "Rejection Reason",
                    help: TorrentCoreHelpCatalog.History.rejectionReason
                ) {
                    Picker("Rejection Reason", selection: $draft.rejectionReason) {
                        Text("All Reasons").tag("")
                        ForEach(historyRejectionReasons, id: \.self) {
                            Text(TorrentCoreDisplayFormatter.splitIdentifier($0)).tag($0)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("history.rejectionReasonFilter")
                }
                Spacer(minLength: 0)
            }

            HStack(alignment: .bottom, spacing: 10) {
                TorrentCoreMacFilterField(title: "Torrent ID") {
                    TextField("Torrent ID", text: $draft.torrentID)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 270)
                        .accessibilityIdentifier("history.torrentIDFilter")
                }
                TorrentCoreMacFilterField(title: "From", help: TorrentCoreHelpCatalog.History.fromDate) {
                    TorrentCoreMacDateTimeFilter(
                        date: $draft.range.fromDate,
                        time: $draft.range.fromTime,
                        bound: .from,
                        accessibilityLabel: "From"
                    )
                }
                TorrentCoreMacFilterField(title: "Through", help: TorrentCoreHelpCatalog.History.toDate) {
                    TorrentCoreMacDateTimeFilter(
                        date: $draft.range.toDate,
                        time: $draft.range.toTime,
                        bound: .to,
                        accessibilityLabel: "Through"
                    )
                }
                TorrentCoreMacFilterButtons(
                    canSearch: draft.isTorrentIDValid,
                    accessibilityPrefix: "history",
                    search: applyFilters,
                    clear: clearFilters,
                    reset: resetFilters
                )
                Spacer(minLength: 0)
            }

            if !draft.isTorrentIDValid {
                Text("Enter a valid Torrent ID.")
                    .torrentCoreFont(.caption)
                    .foregroundStyle(TorrentCoreMacTheme.error)
                    .accessibilityIdentifier("history.torrentIDFilter.error")
            }
        }
        .padding(12)
    }

    private var abandonmentSummary: some View {
        HStack {
            Label(
                "\(session.abandonedHistory.value?.count ?? 0) abandoned torrent records",
                systemImage: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90"
            )
            .foregroundStyle(.secondary)
            Spacer()
            Button("Show Abandoned") {
                // Outcome Abandoned with From and Through at Any, so the list shows what the count counts (TUI-025).
                draft.outcome = TorrentCoreHistoryOutcome.abandoned.rawValue
                draft.range = TorrentCoreMacDateTimeRange()
                applyFilters()
            }
            .buttonStyle(.link)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var historyTable: some View {
        Table(
            currentPage,
            selection: $selectedHistoryKey,
            sortOrder: tableSortOrder,
            columnCustomization: $columnCustomization
        ) {
            Group {
            TableColumn(
                columnTitle(.lastUpdated),
                value: \TorrentCoreMacHistoryTableItem.lastUpdated
            ) {
                Text(TorrentCoreDisplayFormatter.timestamp($0.summary.lastUpdatedAt))
                    .monospacedDigit()
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 165)
            .defaultVisibility(.visible)
            .customizationID("lastUpdated")

            TableColumn(
                columnTitle(.name),
                value: \.name,
                comparator: .localizedStandard
            ) { item in
                Text(item.name)
                    .lineLimit(1)
                    .contextMenu {
                        Button("Inspect History") {
                            selectedHistoryKey = item.id
                        }
                        if item.summary.outcome == .active,
                           let torrentID = item.summary.torrentID
                        {
                            Button("Show in Torrents") {
                                showTorrent(torrentID)
                            }
                        }
                    }
                    .accessibilityIdentifier("history.row")
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 340)
            .defaultVisibility(.visible)
            .disabledCustomizationBehavior(.visibility)
            .customizationID("name")

            TableColumn(columnTitle(.category), value: \.category, comparator: .localizedStandard) {
                Text($0.category)
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 135)
            .defaultVisibility(.visible)
            .customizationID("category")

            TableColumn(columnTitle(.state), value: \.state, comparator: .localizedStandard) {
                Text(TorrentCoreDisplayFormatter.splitIdentifier($0.state))
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 160)
            .defaultVisibility(.visible)
            .customizationID("state")

            TableColumn(columnTitle(.outcome), value: \.outcome, comparator: .localizedStandard) {
                Text($0.outcome)
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 125)
            .defaultVisibility(.visible)
            .customizationID("outcome")

            TableColumn(columnTitle(.progress), value: \.progress) {
                Text(TorrentCoreDisplayFormatter.percent($0.progress))
                    .monospacedDigit()
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 95)
            .defaultVisibility(.visible)
            .customizationID("progress")

            TableColumn(columnTitle(.downloaded), value: \.downloaded) {
                Text(TorrentCoreDisplayFormatter.bytes($0.downloaded))
                    .monospacedDigit()
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 120)
            .defaultVisibility(.visible)
            .customizationID("downloaded")

            TableColumn(columnTitle(.total), value: \.total) {
                Text(TorrentCoreDisplayFormatter.bytes($0.summary.latestTotalBytes))
                    .monospacedDigit()
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 120)
            .defaultVisibility(.visible)
            .customizationID("total")

            TableColumn(columnTitle(.callback), value: \.callback, comparator: .localizedStandard) {
                Text(TorrentCoreDisplayFormatter.splitIdentifier($0.callback))
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 190)
            .defaultVisibility(.visible)
            .customizationID("callback")
            }

            Group {
                TableColumn(columnTitle(.rejectionReason), value: \TorrentCoreMacHistoryTableItem.rejectionReason, comparator: .localizedStandard) {
                    Text(TorrentCoreDisplayFormatter.splitIdentifier($0.rejectionReason))
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 190)
                .defaultVisibility(.hidden)
                .customizationID("rejectionReason")
                TableColumn(columnTitle(.rejectionPhase), value: \TorrentCoreMacHistoryTableItem.rejectionPhase, comparator: .localizedStandard) {
                    Text(TorrentCoreDisplayFormatter.splitIdentifier($0.rejectionPhase))
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 190)
                .defaultVisibility(.hidden)
                .customizationID("rejectionPhase")
            }

            Group {
                TableColumn(
                    columnTitle(.removed),
                    value: \TorrentCoreMacHistoryTableItem.removed
                ) {
                    Text(TorrentCoreDisplayFormatter.timestamp($0.summary.removedAt))
                        .monospacedDigit()
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 165)
                .defaultVisibility(.visible)
                .customizationID("removed")

                TableColumn(
                    columnTitle(.removalReason),
                    value: \TorrentCoreMacHistoryTableItem.removalReason,
                    comparator: .localizedStandard
                ) {
                    Text($0.removalReason)
                        .lineLimit(1)
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 280)
                .defaultVisibility(.visible)
                .customizationID("removalReason")

                TableColumn(columnTitle(.callbackFinalResult), value: \.callbackFinalResult, comparator: .localizedStandard) {
                    Text(TorrentCoreDisplayFormatter.operatorValue($0.summary.completionCallbackFinalResult))
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 200)
                .defaultVisibility(.hidden)
                .customizationID("callbackFinalResult")

                TableColumn(columnTitle(.dataDeleted), value: \.dataDeleted) {
                    Text(yesNo($0.summary.dataDeleted))
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 110)
                .defaultVisibility(.hidden)
                .customizationID("dataDeleted")

                historyDateColumn(
                    .downloadCompleted,
                    sortValue: \.downloadCompleted,
                    displayValue: \.summary.downloadCompletedAt
                )

                TableColumn(columnTitle(.downloadRootPath), value: \.downloadRootPath, comparator: .localizedStandard) {
                    Text(TorrentCoreDisplayFormatter.operatorValue($0.summary.downloadRootPath))
                        .lineLimit(1)
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 320)
                .defaultVisibility(.hidden)
                .customizationID("downloadRootPath")

                historyDateColumn(
                    .downloadStarted,
                    sortValue: \.downloadStarted,
                    displayValue: \.summary.downloadStartedAt
                )

                TableColumn(columnTitle(.infoHash), value: \.infoHash, comparator: .localizedStandard) {
                    Text(TorrentCoreDisplayFormatter.operatorValue($0.summary.infoHash))
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 300)
                .defaultVisibility(.hidden)
                .customizationID("infoHash")
            }

            Group {
                historyDateColumn(
                    .lastActivity,
                    sortValue: \.lastActivity,
                    displayValue: \.summary.lastActivityAt
                )

                TableColumn(columnTitle(.connectedPeers), value: \.connectedPeers) {
                    Text($0.connectedPeers.formatted()).monospacedDigit()
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 120)
                .defaultVisibility(.hidden)
                .customizationID("connectedPeers")

                TableColumn(columnTitle(.downloadRate), value: \.downloadRate) {
                    Text(TorrentCoreDisplayFormatter.rate($0.downloadRate)).monospacedDigit()
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 125)
                .defaultVisibility(.hidden)
                .customizationID("downloadRate")

                TableColumn(columnTitle(.errorMessage), value: \.errorMessage, comparator: .localizedStandard) {
                    Text(TorrentCoreDisplayFormatter.operatorValue($0.summary.latestErrorMessage))
                        .lineLimit(1)
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 300)
                .defaultVisibility(.hidden)
                .customizationID("errorMessage")

                TableColumn(columnTitle(.trackerCount), value: \.trackerCount) {
                    Text($0.trackerCount.formatted()).monospacedDigit()
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 105)
                .defaultVisibility(.hidden)
                .customizationID("trackerCount")

                TableColumn(columnTitle(.uploadRate), value: \.uploadRate) {
                    Text(TorrentCoreDisplayFormatter.rate($0.uploadRate)).monospacedDigit()
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 115)
                .defaultVisibility(.hidden)
                .customizationID("uploadRate")

                TableColumn(columnTitle(.uploaded), value: \.uploaded) {
                    Text(TorrentCoreDisplayFormatter.bytes($0.uploaded)).monospacedDigit()
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 115)
                .defaultVisibility(.hidden)
                .customizationID("uploaded")

                TableColumn(columnTitle(.waitReason), value: \.waitReason, comparator: .localizedStandard) {
                    Text($0.waitReason.isEmpty ? TorrentCoreDisplayFormatter.missing : $0.waitReason)
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 200)
                .defaultVisibility(.hidden)
                .customizationID("waitReason")

                historyDateColumn(
                    .metadataResolved,
                    sortValue: \.metadataResolved,
                    displayValue: \.summary.metadataResolvedAt
                )
            }

            Group {
                TableColumn(
                    columnTitle(.removalKind),
                    value: \TorrentCoreMacHistoryTableItem.removalKind,
                    comparator: .localizedStandard
                ) {
                    Text($0.removalKind.isEmpty ? TorrentCoreDisplayFormatter.missing : $0.removalKind)
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 220)
                .defaultVisibility(.hidden)
                .customizationID("removalKind")

                TableColumn(columnTitle(.removedByCleanup), value: \.removedByCleanup) {
                    Text(yesNo($0.summary.removedByCleanupPolicy))
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 150)
                .defaultVisibility(.hidden)
                .customizationID("removedByCleanup")

                historyDateColumn(
                    .seedingStarted,
                    sortValue: \.seedingStarted,
                    displayValue: \.summary.seedingStartedAt
                )

                TableColumn(columnTitle(.submitted), value: \.submitted) {
                    Text(TorrentCoreDisplayFormatter.timestamp($0.summary.submittedAt))
                        .monospacedDigit()
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 165)
                .defaultVisibility(.hidden)
                .customizationID("submitted")

                TableColumn(columnTitle(.torrentID), value: \.torrentID, comparator: .localizedStandard) {
                    Text(TorrentCoreDisplayFormatter.operatorValue($0.summary.torrentID?.uuidString))
                }
                .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 285)
                .defaultVisibility(.hidden)
                .customizationID("torrentID")
            }
        }
        .accessibilityIdentifier("history.table")
    }

    @TableColumnBuilder<
        TorrentCoreMacHistoryTableItem,
        KeyPathComparator<TorrentCoreMacHistoryTableItem>
    >
    private func historyDateColumn(
        _ column: TorrentCoreMacHistoryColumn,
        sortValue: KeyPath<TorrentCoreMacHistoryTableItem, Date>,
        displayValue: KeyPath<TorrentCoreMacHistoryTableItem, Date?>
    ) -> some TableColumnContent<
        TorrentCoreMacHistoryTableItem,
        KeyPathComparator<TorrentCoreMacHistoryTableItem>
    > {
        let title = TorrentCoreMacHistorySortField.field(for: sortValue)
            .map(sortHeaderTitle) ?? column.title
        TableColumn(TorrentCoreMacText.columnTitle(title, scale: textScale), value: sortValue) {
            Text(TorrentCoreDisplayFormatter.timestamp($0[keyPath: displayValue]))
                .monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 165)
        .defaultVisibility(.hidden)
        .customizationID(column.id)
    }

    private var paginationBar: some View {
        TorrentCoreMacPaginationBar(
            resultCount: sortedItems.count,
            pageIndex: $pageIndex,
            pageSize: pageSizeBinding,
            accessibilityPrefix: "history"
        )
    }

    private var sortButton: some View {
        TorrentCoreMacSortButton(
            descriptors: $sortDescriptors,
            defaultDescriptors: Self.defaultSortDescriptors,
            fieldTitle: { $0.title },
            accessibilityIdentifier: "history.sort"
        )
    }

    private var columnsMenu: some View {
        TorrentCoreMacColumnsMenu<TorrentCoreMacHistoryColumn, TorrentCoreMacHistoryTableItem>(
            customization: $columnCustomization,
            accessibilityIdentifier: "history.columns"
        )
    }

    private var exportMenu: some View {
        TorrentCoreMacExportMenu(
            hasSelection: selectedHistoryItem != nil,
            resultCount: sortedItems.count,
            exportSelected: { export(.selected) },
            exportAll: { export(.all) },
            accessibilityIdentifier: "history.export"
        )
    }

    /// Column title that follows the Text Size setting.
    private func columnTitle(_ field: TorrentCoreMacHistorySortField) -> Text {
        TorrentCoreMacText.columnTitle(sortHeaderTitle(field), scale: textScale)
    }

    private func sortHeaderTitle(_ field: TorrentCoreMacHistorySortField) -> String {
        torrentCoreMacSortHeaderTitle(field.title, field: field, descriptors: sortDescriptors)
    }

    private func export(_ scope: TorrentCoreMacExportScope) {
        let summaries = scope.rows(
            selected: selectedHistoryItem?.summary,
            all: sortedItems.map(\.summary)
        )
        guard !summaries.isEmpty else { return }
        do {
            let fileURL = try TorrentCoreMacTableExport.write(
                headers: Self.exportHeaders,
                rows: summaries.map(Self.exportRow),
                fileName: "history-\(scope.rawValue)-\(TorrentCoreMacTableExport.timestamp()).csv"
            )
            notice = .init(
                kind: .success,
                message: "Exported \(summaries.count.formatted()) row\(summaries.count == 1 ? "" : "s") to Downloads/\(fileURL.lastPathComponent)."
            )
        } catch {
            notice = .init(
                kind: .error,
                message: "Export failed: \(TorrentCoreMacErrorPresenter.message(error))"
            )
        }
    }

    private var historyInspector: some View {
        ScrollView {
            if let detail = session.historyDetail.value {
                VStack(alignment: .leading, spacing: 12) {
                    TorrentCoreMacOverlayTitle(
                        title: TorrentCoreMacOverlayTitle.name(detail.name, or: "History Record"),
                        subtitle: TorrentCoreMacOverlayTitle.subtitle(
                            "History",
                            TorrentCoreDisplayFormatter.codeWords(detail.outcome.rawValue)
                        ),
                        help: TorrentCoreHelpCatalog.History.selectedEntry
                    )
                    .padding(.trailing, 36)
                    historyRelatedData(detail)
                    TorrentCoreMacPhaseBanner(
                        phase: session.historyDetail.phase,
                        lastSuccessfulAt: session.historyDetail.lastSuccessfulAt
                    )
                    TorrentCoreMacOverlayGroup(title: "Record") {
                        TorrentCoreMacOverlayFields {
                            TorrentCoreMacOverlayField(
                                "Outcome",
                                TorrentCoreDisplayFormatter.codeWords(detail.outcome.rawValue)
                            )
                            TorrentCoreMacOverlayField(
                                "State",
                                TorrentCoreDisplayFormatter.codeWords(detail.latestTorrentState)
                            )
                            TorrentCoreMacOverlayField(
                                "Progress",
                                TorrentCoreDisplayFormatter.percent(detail.latestProgressPercent)
                            )
                            TorrentCoreMacOverlayField(
                                "Category",
                                TorrentCoreDisplayFormatter.operatorValue(detail.categoryKey)
                            )
                            TorrentCoreMacOverlayField(
                                "Submitted",
                                TorrentCoreDisplayFormatter.timestamp(detail.submittedAt)
                            )
                            TorrentCoreMacOverlayField(
                                "Last Updated",
                                TorrentCoreDisplayFormatter.timestamp(detail.lastUpdatedAt)
                            )
                        }
                    }
                    TorrentCoreMacOverlayGroup(title: "Removal") {
                        TorrentCoreMacOverlayFields {
                            TorrentCoreMacOverlayField(
                                "Removed",
                                TorrentCoreDisplayFormatter.timestamp(detail.removedAt)
                            )
                            TorrentCoreMacOverlayField(
                                "Removal Kind",
                                TorrentCoreDisplayFormatter.codeWords(detail.removalKind?.rawValue)
                            )
                            TorrentCoreMacOverlayField(
                                "Removal Reason",
                                TorrentCoreDisplayFormatter.codeWords(detail.removalReason)
                            )
                        }
                    }
                    if let rejection = detail.payloadRejection {
                        TorrentCoreMacOverlayGroup(title: "Payload Rejection") {
                            TorrentCoreMacOverlayFields {
                                TorrentCoreMacOverlayField(
                                    "Reason",
                                    TorrentCoreDisplayFormatter.splitIdentifier(rejection.reason)
                                )
                                TorrentCoreMacOverlayField(
                                    "Phase",
                                    TorrentCoreDisplayFormatter.splitIdentifier(rejection.phase)
                                )
                                TorrentCoreMacOverlayField(
                                    "Offending Files",
                                    rejection.offendingFiles.joined(separator: " | ")
                                )
                                TorrentCoreMacOverlayField(
                                    "Observed Files",
                                    rejection.observedFiles.joined(separator: " | ")
                                )
                                TorrentCoreMacOverlayField(
                                    "Next Attempt",
                                    TorrentCoreDisplayFormatter.timestamp(rejection.nextAttemptAt)
                                )
                                TorrentCoreMacOverlayField("Data Deleted", yesNo(detail.dataDeleted))
                            }
                        }
                    }
                    TorrentCoreMacOverlayGroup(title: "Callback Feedback") {
                        TorrentCoreMacOverlayFields {
                            TorrentCoreMacOverlayLongField(
                                "Summary",
                                TorrentCoreCompletionCallbackPresentation.feedbackSummary(
                                    detail.completionCallbackFeedback
                                ) ?? TorrentCoreDisplayFormatter.missing
                            )
                            .accessibilityIdentifier("history.feedback.summary")
                            TorrentCoreMacOverlayField(
                                "Received",
                                TorrentCoreDisplayFormatter.timestamp(
                                    detail.completionCallbackFeedback?.receivedAt
                                ),
                                accessibilityIdentifier: "history.feedback.received"
                            )
                            TorrentCoreMacOverlayField(
                                "Final Result",
                                TorrentCoreDisplayFormatter.operatorValue(
                                    detail.completionCallbackFeedback?.finalState
                                ),
                                accessibilityIdentifier: "history.feedback.finalResult"
                            )
                            TorrentCoreMacOverlayField(
                                "Reason",
                                TorrentCoreDisplayFormatter.operatorValue(
                                    detail.completionCallbackFeedback?.reasonCode
                                ),
                                accessibilityIdentifier: "history.feedback.reason"
                            )
                        }
                    }
                    TorrentCoreMacOverlayGroup(title: "Identifiers") {
                        TorrentCoreMacOverlayFields {
                            historyMagnetRow(detail.magnetURI)
                            TorrentCoreMacOverlayCopyableField(
                                "Info Hash",
                                TorrentCoreDisplayFormatter.operatorValue(detail.infoHash),
                                accessibilityIdentifier: "history.copyInfoHash"
                            )
                            TorrentCoreMacOverlayCopyableField(
                                "Torrent ID",
                                detail.torrentID?.uuidString,
                                accessibilityIdentifier: "history.copyTorrentID"
                            )
                            TorrentCoreMacOverlayCopyableField(
                                "Service Instance ID",
                                detail.serviceInstanceIDLastSeen?.uuidString,
                                accessibilityIdentifier: "history.copyServiceInstanceID"
                            )
                        }
                    }
                }
                .padding(16)
            } else {
                ContentUnavailableView(
                    "Select a History Record",
                    systemImage: "clock",
                    description: Text("Select a record with a torrent identifier to inspect it.")
                )
            }
        }
        .accessibilityIdentifier("history.inspector.content")
        .overlay(alignment: .topTrailing) {
            Button("Close", systemImage: "xmark") {
                isInspectorPresented = false
            }
            .labelStyle(.iconOnly)
            .padding(12)
            .accessibilityIdentifier("history.inspector.close")
        }
    }

    /// Links to the record's related views (UI-001 slice 9, TUI-016, TUI-034; wording agreed 2026-12-07). Torrent
    /// opens the torrent while it is still in TorrentCore; Logs opens Logs set to the torrent's entries.
    private func historyRelatedData(_ detail: TorrentCoreHistoryDetail) -> some View {
        let isActive = detail.outcome == .active
        let isConnected = session.connectionState.isConnected
        let torrentNote = !isActive
            ? "This torrent is no longer in TorrentCore."
            : isConnected ? "" : TorrentCoreFeatureActionError.offline.errorDescription ?? ""
        return TorrentCoreMacRelatedData {
            Button("Torrent", systemImage: "arrow.down.circle") {
                if let torrentID = detail.torrentID {
                    showTorrent(torrentID)
                }
            }
            .disabled(!isActive || !isConnected || detail.torrentID == nil)
            .torrentCoreHelp(torrentNote)
            .accessibilityIdentifier("history.showTorrent")
            Button("Logs", systemImage: "doc.text") {
                if let torrentID = detail.torrentID {
                    showLogs(torrentID)
                }
            }
            .disabled(detail.torrentID == nil)
            .accessibilityIdentifier("history.showLogs")
        }
    }

    private func historyMagnetRow(_ magnetURI: String?) -> some View {
        TorrentCoreMacOverlayLongField(
            "Magnet",
            copyableMagnetURI(magnetURI) ?? TorrentCoreDisplayFormatter.missing,
            lineLimit: 3
        ) {
            Button {
                copyMagnet(magnetURI)
            } label: {
                Label(magnetCopyStatus.label, systemImage: magnetCopyStatus.systemImage)
            }
            .buttonStyle(.borderless)
            .disabled(copyableMagnetURI(magnetURI) == nil)
            .accessibilityIdentifier("history.copyMagnet")
        }
    }

    private func copyMagnet(_ magnetURI: String?) {
        guard let magnetURI = copyableMagnetURI(magnetURI) else {
            return
        }

        magnetCopyResetTask?.cancel()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        magnetCopyStatus = pasteboard.setString(magnetURI, forType: .string) ? .copied : .failed
        magnetCopyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else {
                return
            }
            magnetCopyStatus = .idle
        }
    }

    private func copyableMagnetURI(_ value: String?) -> String? {
        let magnetURI = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return magnetURI.isEmpty ? nil : magnetURI
    }

    /// Any applied filter makes an empty result "No Matching History Records" (UI-001 slice 5, B-06).
    private var hasAppliedFilters: Bool {
        filters != TorrentCoreMacHistoryFilters()
    }

    private var query: TorrentCoreHistoryQuery { filters.query }

    private var sortedItems: [TorrentCoreMacHistoryTableItem] {
        (session.history.value ?? [])
            .map { TorrentCoreMacHistoryTableItem(summary: $0) }
            .sorted(using: comparatorOrder)
    }

    private var currentPage: [TorrentCoreMacHistoryTableItem] {
        TorrentCoreMacTableSupport.page(
            sortedItems,
            index: pageIndex,
            size: pageSize
        )
    }

    private var comparatorOrder: [KeyPathComparator<TorrentCoreMacHistoryTableItem>] {
        sortDescriptors.map { $0.field.comparator(descending: $0.descending) }
    }

    private var tableSortOrder: Binding<[KeyPathComparator<TorrentCoreMacHistoryTableItem>]> {
        Binding(
            get: { comparatorOrder },
            set: { proposed in
                guard let comparator = proposed.first,
                      let field = TorrentCoreMacHistorySortField.field(for: comparator.keyPath)
                else { return }
                sortDescriptors = [
                    .init(field: field, descending: comparator.order == .reverse),
                ]
            }
        )
    }

    private var pageSize: Int {
        TorrentCoreMacTableSupport.pageSizes.contains(storedPageSize)
            ? storedPageSize
            : TorrentCoreMacTableSupport.defaultPageSize
    }

    private var pageSizeBinding: Binding<Int> {
        Binding(
            get: { pageSize },
            set: { newValue in
                guard TorrentCoreMacTableSupport.pageSizes.contains(newValue) else { return }
                storedPageSize = newValue
                pageIndex = 0
                reconcileSelectionWithCurrentPage()
            }
        )
    }

    private var selectedHistoryItem: TorrentCoreMacHistoryTableItem? {
        guard let selectedHistoryKey else { return nil }
        return sortedItems.first(where: { $0.id == selectedHistoryKey })
    }

    private func clampPageAndReconcileSelection() {
        pageIndex = TorrentCoreMacTableSupport.clampedPageIndex(
            pageIndex,
            count: sortedItems.count,
            size: pageSize
        )
        reconcileSelectionWithCurrentPage()
    }

    private func reconcileSelectionWithCurrentPage() {
        guard let selectedHistoryKey else { return }
        guard currentPage.contains(where: { $0.id == selectedHistoryKey }) else {
            self.selectedHistoryKey = nil
            selectedTorrentID = nil
            isInspectorPresented = false
            return
        }
    }

    private var historyCategoryOptions: [String] {
        uniqueOptions(
            (session.historyFilterOptions.value?.categoryKeys ?? [])
                + (session.history.value ?? []).compactMap(\.categoryKey),
            preserving: draft.categoryKey
        )
    }

    private var historyRejectionReasons: [String] {
        uniqueOptions((session.historyFilterOptions.value?.rejectionReasons ?? [])
            + (session.history.value ?? []).compactMap { $0.payloadRejection?.reason }, preserving: draft.rejectionReason)
    }

    private var historyStateOptions: [String] {
        uniqueOptions(
            (session.historyFilterOptions.value?.states ?? [])
                + (session.history.value ?? []).compactMap(\.latestTorrentState),
            preserving: draft.state
        )
    }

    private func uniqueOptions(
        _ values: [String],
        preserving selectedValue: String
    ) -> [String] {
        (values + [selectedValue])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { result, value in
                if !result.contains(where: {
                    $0.localizedCaseInsensitiveCompare(value) == .orderedSame
                }) {
                    result.append(value)
                }
            }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var unavailableMessage: String {
        if case .loading = session.history.phase {
            return "Requesting torrent history from TorrentCore."
        }
        return switch session.connectionState {
        case .noProfile:
            "Create or select a connection before loading history."
        case let .offline(_, _, message):
            message
        case .connecting:
            "Checking TorrentCore.Service…"
        case .notConnected:
            "Refresh to connect to the selected TorrentCore installation."
        case .connected:
            "TorrentCore did not return history."
        }
    }

    private var unavailableTitle: String {
        if case .loading = session.history.phase {
            return "Loading History"
        }
        return "History Unavailable"
    }

    private var unavailableSystemImage: String {
        if case .loading = session.history.phase {
            return "arrow.trianglehead.2.clockwise"
        }
        return "clock.arrow.trianglehead.counterclockwise.rotate.90"
    }

    private func applyFilters() {
        guard draft.isTorrentIDValid else { return }
        filters = draft
        pageIndex = 0
        selectedHistoryKey = nil
        selectedTorrentID = nil
        isInspectorPresented = false
        contextChanged()
    }

    private func clearFilters() {
        draft = TorrentCoreMacHistoryFilters()
        applyFilters()
    }

    private func resetFilters() {
        draft = .defaultFilters()
        applyFilters()
    }

    static let defaultSortDescriptors = [
        TorrentCoreMacSortDescriptor(
            field: TorrentCoreMacHistorySortField.lastUpdated,
            descending: true
        ),
    ]

    static let exportHeaders = [
        "Category Key",
        "Completion Callback Final Result",
        "Data Deleted",
        "Download Completed At",
        "Download Root Path",
        "Download Started At",
        "Info Hash",
        "Last Activity At",
        "Last Updated At",
        "Latest Callback Status",
        "Latest Connected Peer Count",
        "Latest Download Rate Bytes Per Second",
        "Latest Downloaded Bytes",
        "Latest Error Message",
        "Latest Progress Percent",
        "Latest Torrent State",
        "Latest Total Bytes",
        "Latest Tracker Count",
        "Latest Upload Rate Bytes Per Second",
        "Latest Uploaded Bytes",
        "Latest Wait Reason",
        "Metadata Resolved At",
        "Name",
        "Outcome",
        "Removal Kind",
        "Removal Reason",
        "Removed At",
        "Removed by Cleanup Policy",
        "Seeding Started At",
        "Submitted At",
        "Torrent ID",
        "Rejection Reason", "Rejection Phase", "Rejection Offending Files", "Rejection Observed Files", "Rejection Next Attempt",
    ]

    static func exportRow(_ value: TorrentCoreHistorySummary) -> [String] {
        func yesNo(_ value: Bool) -> String { value ? "Yes" : "No" }
        return [
            value.categoryKey ?? "",
            value.completionCallbackFinalResult ?? "",
            yesNo(value.dataDeleted),
            TorrentCoreMacTableExport.localTimestamp(value.downloadCompletedAt),
            value.downloadRootPath ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.downloadStartedAt),
            value.infoHash ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.lastActivityAt),
            TorrentCoreMacTableExport.localTimestamp(value.lastUpdatedAt),
            value.latestCallbackStatus ?? "",
            String(value.latestConnectedPeerCount),
            String(value.latestDownloadRateBytesPerSecond),
            String(value.latestDownloadedBytes),
            value.latestErrorMessage ?? "",
            String(
                format: "%.1f",
                locale: Locale(identifier: "en_US_POSIX"),
                value.latestProgressPercent
            ),
            value.latestTorrentState ?? "",
            value.latestTotalBytes.map(String.init) ?? "",
            String(value.latestTrackerCount),
            String(value.latestUploadRateBytesPerSecond),
            String(value.latestUploadedBytes),
            value.latestWaitReason ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.metadataResolvedAt),
            value.name ?? "",
            value.outcome.rawValue,
            value.removalKind?.rawValue ?? "",
            value.removalReason ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.removedAt),
            yesNo(value.removedByCleanupPolicy),
            TorrentCoreMacTableExport.localTimestamp(value.seedingStartedAt),
            TorrentCoreMacTableExport.localTimestamp(value.submittedAt),
            value.torrentID?.uuidString ?? "",
            value.payloadRejection?.reason ?? "", value.payloadRejection?.phase ?? "",
            value.payloadRejection?.offendingFiles.joined(separator: " | ") ?? "",
            value.payloadRejection?.observedFiles.joined(separator: " | ") ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.payloadRejection?.nextAttemptAt),
        ]
    }

    private func yesNo(_ value: Bool) -> String {
        value ? "Yes" : "No"
    }
}

private extension String {
    var nilIfBlank: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
