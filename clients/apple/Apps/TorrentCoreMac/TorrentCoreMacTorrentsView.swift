import Foundation
import SwiftUI
import TorrentCoreAPI
import TorrentCoreFeatures

enum TorrentCoreMacTorrentSortField: String, CaseIterable, Codable, Identifiable {
    case name
    case category
    case state
    case progress
    case download
    case upload
    case peers
    case trackers
    case downloaded
    case total
    case reason
    case queue
    case priority
    case held
    case torrentID
    case added
    case completed
    case lastActivity
    case noProgressSince
    case lastYielded
    case error
    case callback
    case callbackPendingSince
    case callbackInvoked
    case callbackError
    case queueHeld
    case downloadYielded

    var id: Self { self }

    var title: String {
        switch self {
        case .name: "Name"
        case .category: "Category"
        case .state: "State"
        case .progress: "Progress"
        case .download: "Download"
        case .upload: "Upload"
        case .peers: "Peers"
        case .trackers: "Trackers"
        case .downloaded: "Downloaded"
        case .total: "Total"
        case .reason: "Reason"
        case .queue: "Queue #"
        case .priority: "Priority #"
        case .held: "Held #"
        case .torrentID: "Torrent ID"
        case .added: "Added"
        case .completed: "Completed"
        case .lastActivity: "Last Activity"
        case .noProgressSince: "No Progress Since"
        case .lastYielded: "Last Yielded"
        case .error: "Error"
        case .callback: "Callback"
        case .callbackPendingSince: "Callback Pending Since"
        case .callbackInvoked: "Callback Invoked"
        case .callbackError: "Callback Error"
        case .queueHeld: "Queue Held"
        case .downloadYielded: "Download Yielded"
        }
    }

    func comparator(descending: Bool) -> KeyPathComparator<TorrentCoreTorrentListItem> {
        let order: SortOrder = descending ? .reverse : .forward
        return switch self {
        case .name:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.name,
                comparator: .localizedStandard,
                order: order
            )
        case .category:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.category,
                comparator: .localizedStandard,
                order: order
            )
        case .state:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.state,
                comparator: .localizedStandard,
                order: order
            )
        case .progress:
            KeyPathComparator(\TorrentCoreTorrentListItem.progress, order: order)
        case .download:
            KeyPathComparator(\TorrentCoreTorrentListItem.downloadRate, order: order)
        case .upload:
            KeyPathComparator(\TorrentCoreTorrentListItem.uploadRate, order: order)
        case .peers:
            KeyPathComparator(\TorrentCoreTorrentListItem.peers, order: order)
        case .trackers:
            KeyPathComparator(\TorrentCoreTorrentListItem.trackerCount, order: order)
        case .downloaded:
            KeyPathComparator(\TorrentCoreTorrentListItem.downloadedBytes, order: order)
        case .total:
            KeyPathComparator(\TorrentCoreTorrentListItem.totalSortValue, order: order)
        case .reason:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.reason,
                comparator: .localizedStandard,
                order: order
            )
        case .queue:
            KeyPathComparator(\TorrentCoreTorrentListItem.queueSortValue, order: order)
        case .priority:
            KeyPathComparator(\TorrentCoreTorrentListItem.priorityQueueSortValue, order: order)
        case .held:
            KeyPathComparator(\TorrentCoreTorrentListItem.heldQueueSortValue, order: order)
        case .torrentID:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.torrentIDText,
                comparator: .localizedStandard,
                order: order
            )
        case .added:
            KeyPathComparator(\TorrentCoreTorrentListItem.addedAt, order: order)
        case .completed:
            KeyPathComparator(\TorrentCoreTorrentListItem.completedSortValue, order: order)
        case .lastActivity:
            KeyPathComparator(\TorrentCoreTorrentListItem.lastActivitySortValue, order: order)
        case .noProgressSince:
            KeyPathComparator(\TorrentCoreTorrentListItem.noProgressSortValue, order: order)
        case .lastYielded:
            KeyPathComparator(\TorrentCoreTorrentListItem.lastYieldedSortValue, order: order)
        case .error:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.errorText,
                comparator: .localizedStandard,
                order: order
            )
        case .callback:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.callbackText,
                comparator: .localizedStandard,
                order: order
            )
        case .callbackPendingSince:
            KeyPathComparator(\TorrentCoreTorrentListItem.callbackPendingSortValue, order: order)
        case .callbackInvoked:
            KeyPathComparator(\TorrentCoreTorrentListItem.callbackInvokedSortValue, order: order)
        case .callbackError:
            KeyPathComparator(
                \TorrentCoreTorrentListItem.callbackErrorText,
                comparator: .localizedStandard,
                order: order
            )
        case .queueHeld:
            KeyPathComparator(\TorrentCoreTorrentListItem.queueHeldSortValue, order: order)
        case .downloadYielded:
            KeyPathComparator(\TorrentCoreTorrentListItem.downloadYieldedSortValue, order: order)
        }
    }

    static func field(
        for keyPath: PartialKeyPath<TorrentCoreTorrentListItem>
    ) -> Self? {
        switch keyPath {
        case \TorrentCoreTorrentListItem.name:
            .name
        case \TorrentCoreTorrentListItem.category:
            .category
        case \TorrentCoreTorrentListItem.state:
            .state
        case \TorrentCoreTorrentListItem.progress:
            .progress
        case \TorrentCoreTorrentListItem.downloadRate:
            .download
        case \TorrentCoreTorrentListItem.uploadRate:
            .upload
        case \TorrentCoreTorrentListItem.peers:
            .peers
        case \TorrentCoreTorrentListItem.trackerCount:
            .trackers
        case \TorrentCoreTorrentListItem.downloadedBytes:
            .downloaded
        case \TorrentCoreTorrentListItem.totalSortValue:
            .total
        case \TorrentCoreTorrentListItem.reason:
            .reason
        case \TorrentCoreTorrentListItem.queueSortValue:
            .queue
        case \TorrentCoreTorrentListItem.priorityQueueSortValue:
            .priority
        case \TorrentCoreTorrentListItem.heldQueueSortValue:
            .held
        case \TorrentCoreTorrentListItem.torrentIDText:
            .torrentID
        case \TorrentCoreTorrentListItem.addedAt:
            .added
        case \TorrentCoreTorrentListItem.completedSortValue:
            .completed
        case \TorrentCoreTorrentListItem.lastActivitySortValue:
            .lastActivity
        case \TorrentCoreTorrentListItem.noProgressSortValue:
            .noProgressSince
        case \TorrentCoreTorrentListItem.lastYieldedSortValue:
            .lastYielded
        case \TorrentCoreTorrentListItem.errorText:
            .error
        case \TorrentCoreTorrentListItem.callbackText:
            .callback
        case \TorrentCoreTorrentListItem.callbackPendingSortValue:
            .callbackPendingSince
        case \TorrentCoreTorrentListItem.callbackInvokedSortValue:
            .callbackInvoked
        case \TorrentCoreTorrentListItem.callbackErrorText:
            .callbackError
        case \TorrentCoreTorrentListItem.queueHeldSortValue:
            .queueHeld
        case \TorrentCoreTorrentListItem.downloadYieldedSortValue:
            .downloadYielded
        default:
            nil
        }
    }
}

private enum TorrentCoreMacTorrentColumn: String, CaseIterable, Identifiable, TorrentCoreMacTableColumn {
    case name
    case state
    case progress
    case download
    case peers
    case category
    case reason
    case queue = "queuePosition"
    case priority = "priorityQueuePosition"
    case held = "heldQueuePosition"
    case torrentID
    case upload
    case trackers
    case downloaded
    case total
    case added
    case completed
    case lastActivity
    case noProgressSince
    case lastYielded
    case callback
    case callbackPendingSince
    case callbackInvoked
    case callbackError
    case error
    case queueHeld
    case downloadYielded

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: "Name"
        case .state: "State"
        case .progress: "Progress"
        case .download: "Download"
        case .peers: "Peers"
        case .category: "Category"
        case .reason: "Reason"
        case .queue: "Queue #"
        case .priority: "Priority #"
        case .held: "Held #"
        case .torrentID: "Torrent ID"
        case .upload: "Upload"
        case .trackers: "Trackers"
        case .downloaded: "Downloaded"
        case .total: "Total"
        case .added: "Added"
        case .completed: "Completed"
        case .lastActivity: "Last Activity"
        case .noProgressSince: "No Progress Since"
        case .lastYielded: "Last Yielded"
        case .callback: "Callback"
        case .callbackPendingSince: "Callback Pending Since"
        case .callbackInvoked: "Callback Invoked"
        case .callbackError: "Callback Error"
        case .error: "Error"
        case .queueHeld: "Queue Held"
        case .downloadYielded: "Download Yielded"
        }
    }

    var canHide: Bool { self != .name }
    var isDefaultVisible: Bool {
        switch self {
        case .name, .state, .progress, .download, .peers, .category,
             .queue, .priority, .held:
            true
        default:
            false
        }
    }
}

private extension TorrentCoreTorrentListItem {
    var torrentIDText: String { summary.torrentID?.uuidString ?? "" }
    var trackerCount: Int { summary.trackerCount }
    var downloadedBytes: Int64 { summary.downloadedBytes }
    var totalSortValue: Int64 { summary.totalBytes ?? .min }
    var completedSortValue: Date { summary.completedAt ?? .distantPast }
    var lastActivitySortValue: Date { summary.lastActivityAt ?? .distantPast }
    var noProgressSortValue: Date { summary.downloadNoProgressStartedAt ?? .distantPast }
    var lastYieldedSortValue: Date { summary.downloadLastYieldedAt ?? .distantPast }
    var errorText: String { summary.errorMessage ?? "" }
    var callbackText: String { summary.completionCallbackStateLabel ?? "" }
    var callbackPendingSortValue: Date { summary.completionCallbackPendingSince ?? .distantPast }
    var callbackInvokedSortValue: Date { summary.completionCallbackInvokedAt ?? .distantPast }
    var callbackErrorText: String { summary.completionCallbackLastError ?? "" }
    var queueHeldSortValue: Int { summary.isQueueHeld ? 1 : 0 }
    var downloadYieldedSortValue: Int { summary.isDownloadYielded ? 1 : 0 }
}

/// Torrents' filters (UI-001 slice 6). The shell holds the applied filters; Search copies the edited fields into them,
/// as on every other table (operator). They filter the loaded list in the app.
struct TorrentCoreMacTorrentFilters: TorrentCoreMacSavedFilters {
    static let storageKey = "TorrentCore.Mac.Torrents.Filters.v1"

    var searchText = ""
    var state = ""
    var category = ""
    var reason = ""

    /// Builds before 1.6.0 saved State, Category, and Reason under their own keys.
    static func unsaved(defaults: UserDefaults) -> Self {
        .init(
            state: defaults.string(forKey: "TorrentCore.Mac.Torrents.StateFilter.v1") ?? "",
            category: defaults.string(forKey: "TorrentCore.Mac.Torrents.CategoryFilter.v1") ?? "",
            reason: defaults.string(forKey: "TorrentCore.Mac.Torrents.ReasonFilter.v1") ?? ""
        )
    }
}

struct TorrentCoreMacTorrentsView: View {
    @Environment(\.torrentCoreTextScale) private var textScale
    @AppStorage("TorrentCore.Mac.Torrents.PageSize.v1")
    private var storedPageSize = TorrentCoreTablePageSize.defaultValue.rawValue
    @AppStorage("TorrentCore.Mac.Torrents.Sort.v2")
    private var storedSort = ""
    @AppStorage("TorrentCore.Mac.Torrents.Columns.v1")
    private var columnCustomization =
        TableColumnCustomization<TorrentCoreTorrentListItem>()
    @AppStorage("TorrentCore.Mac.Torrents.OverlayWidth.v1")
    private var overlayWidth = 390.0

    let session: TorrentCoreFeatureSession
    @Binding var filters: TorrentCoreMacTorrentFilters
    @Binding var pageIndex: Int
    @Binding var selectedTorrentID: UUID?
    @Binding var isInspectorPresented: Bool
    let contextChanged: () -> Void
    let showHistory: (UUID) -> Void
    let showLogs: (UUID) -> Void

    /// The fields as edited; Search applies them.
    @State private var draft: TorrentCoreMacTorrentFilters
    @State private var sortDescriptors: [
        TorrentCoreMacSortDescriptor<TorrentCoreMacTorrentSortField>
    ]
    @State private var isActing = false
    @Environment(TorrentCoreMacMessageCenter.self) private var messages
    @State private var pendingRemoval: PendingRemoval?
    @State private var isPeersPresented = false
    @State private var isTrackersPresented = false
    @State private var isMetadataResetConfirmationPresented = false
    @State private var isCallbackRetryConfirmationPresented = false

    init(
        session: TorrentCoreFeatureSession,
        filters: Binding<TorrentCoreMacTorrentFilters>,
        pageIndex: Binding<Int>,
        selectedTorrentID: Binding<UUID?>,
        isInspectorPresented: Binding<Bool>,
        contextChanged: @escaping () -> Void,
        showHistory: @escaping (UUID) -> Void,
        showLogs: @escaping (UUID) -> Void
    ) {
        self.session = session
        _filters = filters
        _pageIndex = pageIndex
        _draft = State(initialValue: filters.wrappedValue)
        _selectedTorrentID = selectedTorrentID
        _isInspectorPresented = isInspectorPresented
        self.contextChanged = contextChanged
        self.showHistory = showHistory
        self.showLogs = showLogs

        let defaults = UserDefaults.standard
        let stored = defaults.string(
            forKey: "TorrentCore.Mac.Torrents.Sort.v2"
        ) ?? ""
        let priorStored = defaults.string(
            forKey: "TorrentCore.Mac.Torrents.Sort.v1"
        ) ?? ""
        let storedField = defaults.string(
            forKey: "TorrentCore.Mac.Torrents.SortField.v1"
        )
        let field = TorrentCoreMacTorrentSortField(rawValue: storedField ?? "") ?? .name
        let descending = defaults.bool(
            forKey: "TorrentCore.Mac.Torrents.SortDescending.v1"
        )
        let orderedSort = TorrentCoreMacSortStorage.decode(
            stored,
            as: TorrentCoreMacTorrentSortField.self
        )
        let priorOrderedSort = TorrentCoreMacSortStorage.decode(
            priorStored,
            as: TorrentCoreMacTorrentSortField.self
        )
        let migratedSort: [TorrentCoreMacSortDescriptor<TorrentCoreMacTorrentSortField>]
        if let orderedSort {
            migratedSort = orderedSort
        } else if let priorOrderedSort {
            migratedSort = priorOrderedSort == Self.legacyDefaultSortDescriptors
                ? Self.defaultSortDescriptors
                : priorOrderedSort
        } else if storedField != nil {
            let legacySort = [TorrentCoreMacSortDescriptor(field: field, descending: descending)]
            migratedSort = legacySort == Self.legacyDefaultSortDescriptors
                ? Self.defaultSortDescriptors
                : legacySort
        } else {
            migratedSort = Self.defaultSortDescriptors
        }
        _sortDescriptors = State(initialValue: migratedSort)
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()

            TorrentCoreMacPhaseBanner(
                phase: session.torrents.phase,
                lastSuccessfulAt: session.torrents.lastSuccessfulAt
            )
            .padding(.horizontal, 12)
            .padding(.top, 8)

            if let summaries = session.torrents.value {
                if summaries.isEmpty {
                    emptyTorrentList
                } else if filteredAndSortedItems.isEmpty {
                    noFilterMatches
                } else {
                    torrentTable
                    Divider()
                    paginationBar
                }
            } else {
                unavailableTorrentList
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
            TorrentCoreMacTorrentInspector(
                session: session,
                selectedItem: selectedItem,
                isActing: isActing,
                close: { isInspectorPresented = false },
                pause: pauseSelected,
                resume: resumeSelected,
                makeNext: makeNextSelected,
                hold: holdSelected,
                releaseHold: releaseHoldSelected,
                resumeNext: resumeNextSelected,
                resumeOnHold: resumeOnHoldSelected,
                showPeers: { isPeersPresented = true },
                showTrackers: { isTrackersPresented = true },
                showHistory: {
                    if let torrentID = selectedItem?.summary.torrentID {
                        showHistory(torrentID)
                    }
                },
                showLogs: {
                    if let torrentID = selectedItem?.summary.torrentID {
                        showLogs(torrentID)
                    }
                },
                refreshMetadata: refreshSelectedMetadata,
                requestMetadataReset: {
                    isMetadataResetConfirmationPresented = true
                },
                requestCallbackRetry: {
                    isCallbackRetryConfirmationPresented = true
                },
                requestRemoval: { deleteData in
                    guard let selectedItem else {
                        return
                    }
                    pendingRemoval = PendingRemoval(
                        item: selectedItem,
                        deleteData: deleteData
                    )
                }
            )
        }
        .sheet(isPresented: $isPeersPresented) {
            if let selectedItem, let torrentID = selectedItem.summary.torrentID {
                TorrentCoreMacPeersSheet(
                    session: session,
                    torrentID: torrentID,
                    torrentName: selectedItem.name
                )
                .torrentCoreContentBackground()
            }
        }
        .sheet(isPresented: $isTrackersPresented) {
            if let selectedItem, let torrentID = selectedItem.summary.torrentID {
                TorrentCoreMacTrackersSheet(
                    session: session,
                    torrentID: torrentID,
                    torrentName: selectedItem.name
                )
                .torrentCoreContentBackground()
            }
        }
        .onChange(of: selectedTorrentID) { _, newValue in
            isInspectorPresented = newValue != nil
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
        .onChange(of: session.torrents.value) { _, summaries in
            clampPageAndReconcileSelection()
        }
        .onChange(of: sortDescriptors) { _, descriptors in
            storedSort = TorrentCoreMacSortStorage.encode(descriptors)
            pageIndex = 0
            reconcileSelectionWithCurrentPage()
        }
        .confirmationDialog(
            pendingRemoval?.deleteData == true
                ? "Remove Torrent and Delete Data?"
                : "Remove Torrent?",
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pendingRemoval {
                Button(
                    pendingRemoval.deleteData
                        ? "Remove & Delete Data"
                        : "Remove Torrent",
                    role: .destructive
                ) {
                    performRemoval(pendingRemoval)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingRemoval = nil
            }
        } message: {
            if let pendingRemoval {
                Text(
                    pendingRemoval.deleteData
                        ? "Remove “\(pendingRemoval.item.name)” from TorrentCore and permanently delete its downloaded data from disk?"
                        : "Remove “\(pendingRemoval.item.name)” from TorrentCore tracking? Downloaded data will remain on disk."
                )
            }
        }
        .confirmationDialog(
            "Reset Metadata Session?",
            isPresented: $isMetadataResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Reset Metadata Session", role: .destructive) {
                resetSelectedMetadata()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Stop the current metadata resolution session and start it again for the selected torrent?"
            )
        }
        .confirmationDialog(
            "Retry Completion Callback?",
            isPresented: $isCallbackRetryConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Retry Callback") {
                retrySelectedCallback()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Ask TorrentCore to invoke the completion callback again for the selected torrent?"
            )
        }
        .torrentCoreRefreshWhileVisible(
            session: session,
            context: refreshContext,
            isEnabled: !isPeersPresented
                && !isTrackersPresented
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

    /// Labels above the fields; Search · Clear Filters · Reset Filters right after the last field (B-09).
    private var filterBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TorrentCoreMacFilterField(title: "Name", help: TorrentCoreHelpCatalog.Torrents.name) {
                TextField("Search by name", text: $draft.searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 180, idealWidth: 260, maxWidth: 340)
                    .accessibilityIdentifier("torrents.search")
            }

            TorrentCoreMacFilterField(title: "State", help: TorrentCoreHelpCatalog.Torrents.state) {
                Picker("State", selection: $draft.state) {
                    Text("All States").tag("")
                    // The Service sends the states (UI-001 A-01); Native keeps no list of its own.
                    ForEach(session.allowedValues.value?.torrentStates ?? [], id: \.self) { state in
                        Text(TorrentCoreDisplayFormatter.splitIdentifier(state))
                            .tag(state)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("torrents.stateFilter")
            }

            TorrentCoreMacFilterField(title: "Category", help: TorrentCoreHelpCatalog.Torrents.category) {
                Picker("Category", selection: $draft.category) {
                    Text("All Categories").tag("")
                    Text("Uncategorized").tag(Self.uncategorizedFilter)
                    ForEach(categoryOptions, id: \.self) { category in
                        Text(category).tag(category)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("torrents.categoryFilter")
            }

            TorrentCoreMacFilterField(title: "Reason") {
                Picker("Reason", selection: $draft.reason) {
                    Text("All Reasons").tag("")
                    ForEach(reasonFilterOptions, id: \.self) { reason in
                        Text(reason.isEmpty ? "Not waiting" : TorrentCoreDisplayFormatter.splitIdentifier(reason))
                            .tag(reason.isEmpty ? Self.notWaitingFilter : reason)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("torrents.reasonFilter")
            }

            TorrentCoreMacFilterButtons(
                accessibilityPrefix: "torrents",
                search: applyFilters,
                clear: clearFilters,
                reset: resetFilters
            )

            Spacer()

            if isActing || session.activeMutation != nil {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Torrent action in progress")
            }
        }
        .padding(12)
    }

    private func applyFilters() {
        filters = draft
        pageIndex = 0
        reconcileSelectionWithCurrentPage()
    }

    /// Clear Filters, which the empty-result message names (UI-001 slice 5, B-06).
    private func clearFilters() {
        draft = TorrentCoreMacTorrentFilters()
        applyFilters()
    }

    /// Torrents' default filters are no filters, so Reset Filters clears them.
    private func resetFilters() {
        clearFilters()
    }

    private var torrentTable: some View {
        Table(
            currentPage,
            selection: tableSelection,
            sortOrder: tableSortOrder,
            columnCustomization: $columnCustomization
        ) {
            torrentPrimaryColumns
            torrentQueueColumns
            torrentDiagnosticColumns
            torrentCallbackColumns
        }
        .accessibilityIdentifier("torrents.table")
    }

    @TableColumnBuilder<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    >
    private var torrentPrimaryColumns: some TableColumnContent<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    > {
        TableColumn(
            columnTitle(.name),
            value: \.name,
            comparator: .localizedStandard
        ) { item in
            Text(item.name)
                .lineLimit(1)
                .contextMenu { torrentContextMenu(item) }
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 340)
        .defaultVisibility(.visible)
        .disabledCustomizationBehavior(.visibility)
        .customizationID(TorrentCoreMacTorrentColumn.name.id)

        TableColumn(
            columnTitle(.state),
            value: \.state,
            comparator: .localizedStandard
        ) { item in
            Text(TorrentCoreDisplayFormatter.state(item.summary.state))
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 145)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.state.id)

        TableColumn(columnTitle(.progress), value: \.progress) { item in
            HStack(spacing: 6) {
                ProgressView(value: item.progress, total: 100)
                // The hidden widest value ("100.0%") sizes the label, so 100% keeps its % sign; the bar takes
                // any shortfall when the column is narrow.
                Text(TorrentCoreDisplayFormatter.percent(100))
                    .monospacedDigit()
                    .fixedSize()
                    .hidden()
                    .overlay(alignment: .trailing) {
                        Text(TorrentCoreDisplayFormatter.percent(item.progress))
                            .monospacedDigit()
                            .fixedSize()
                    }
            }
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 160)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.progress.id)

        TableColumn(columnTitle(.download), value: \.downloadRate) { item in
            Text(TorrentCoreDisplayFormatter.rate(item.downloadRate))
                .monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 105)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.download.id)

        TableColumn(columnTitle(.peers), value: \.peers) { item in
            Text(item.peers.formatted())
                .monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 65)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.peers.id)

        TableColumn(
            columnTitle(.category),
            value: \.category,
            comparator: .localizedStandard
        ) { item in
            Text(TorrentCoreDisplayFormatter.category(item.summary.categoryKey))
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 125)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.category.id)
    }

    @TableColumnBuilder<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    >
    private var torrentQueueColumns: some TableColumnContent<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    > {
        textColumn(.reason, field: .reason, value: \.reason, ideal: 175)

        TableColumn(columnTitle(.queue), value: \.queueSortValue) { item in
            Text(item.queuePosition?.formatted() ?? TorrentCoreDisplayFormatter.missing).monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 68)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.queue.id)

        TableColumn(columnTitle(.priority), value: \.priorityQueueSortValue) { item in
            Text(item.priorityQueuePosition?.formatted() ?? TorrentCoreDisplayFormatter.missing).monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 78)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.priority.id)

        TableColumn(columnTitle(.held), value: \.heldQueueSortValue) { item in
            Text(item.heldQueuePosition?.formatted() ?? TorrentCoreDisplayFormatter.missing).monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 64)
        .defaultVisibility(.visible)
        .customizationID(TorrentCoreMacTorrentColumn.held.id)

        textColumn(
            .torrentID,
            field: .torrentID,
            value: \.torrentIDText,
            ideal: 285
        )

        TableColumn(columnTitle(.upload), value: \.uploadRate) { item in
            Text(TorrentCoreDisplayFormatter.rate(item.uploadRate)).monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 105)
        .defaultVisibility(.hidden)
        .customizationID(TorrentCoreMacTorrentColumn.upload.id)

        TableColumn(columnTitle(.trackers), value: \.trackerCount) { item in
            Text(item.trackerCount.formatted()).monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 76)
        .defaultVisibility(.hidden)
        .customizationID(TorrentCoreMacTorrentColumn.trackers.id)

        TableColumn(columnTitle(.downloaded), value: \.downloadedBytes) { item in
            Text(TorrentCoreDisplayFormatter.bytes(item.downloadedBytes)).monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 120)
        .defaultVisibility(.hidden)
        .customizationID(TorrentCoreMacTorrentColumn.downloaded.id)

        TableColumn(columnTitle(.total), value: \.totalSortValue) { item in
            Text(TorrentCoreDisplayFormatter.bytes(item.summary.totalBytes)).monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 115)
        .defaultVisibility(.hidden)
        .customizationID(TorrentCoreMacTorrentColumn.total.id)
    }

    @TableColumnBuilder<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    >
    private var torrentDiagnosticColumns: some TableColumnContent<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    > {
        dateColumn(.added, field: .added, value: \.summary.addedAt)
        sortableOptionalDateColumn(
            .completed,
            field: .completed,
            sortValue: \.completedSortValue,
            value: \.summary.completedAt
        )
        sortableOptionalDateColumn(
            .lastActivity,
            field: .lastActivity,
            sortValue: \.lastActivitySortValue,
            value: \.summary.lastActivityAt
        )
        sortableOptionalDateColumn(
            .noProgressSince,
            field: .noProgressSince,
            sortValue: \.noProgressSortValue,
            value: \.summary.downloadNoProgressStartedAt
        )
        sortableOptionalDateColumn(
            .lastYielded,
            field: .lastYielded,
            sortValue: \.lastYieldedSortValue,
            value: \.summary.downloadLastYieldedAt
        )
        textColumn(
            .error,
            field: .error,
            value: \.errorText,
            ideal: 300
        )
        TableColumn(columnTitle(.queueHeld), value: \.queueHeldSortValue) { item in
            Text(yesNo(item.summary.isQueueHeld))
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 100)
        .defaultVisibility(.hidden)
        .customizationID(TorrentCoreMacTorrentColumn.queueHeld.id)
        TableColumn(columnTitle(.downloadYielded), value: \.downloadYieldedSortValue) { item in
            Text(yesNo(item.summary.isDownloadYielded))
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 125)
        .defaultVisibility(.hidden)
        .customizationID(TorrentCoreMacTorrentColumn.downloadYielded.id)
    }

    @TableColumnBuilder<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    >
    private var torrentCallbackColumns: some TableColumnContent<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    > {
        textColumn(
            .callback,
            field: .callback,
            value: \.callbackText,
            ideal: 190
        )
        sortableOptionalDateColumn(
            .callbackPendingSince,
            field: .callbackPendingSince,
            sortValue: \.callbackPendingSortValue,
            value: \.summary.completionCallbackPendingSince
        )
        sortableOptionalDateColumn(
            .callbackInvoked,
            field: .callbackInvoked,
            sortValue: \.callbackInvokedSortValue,
            value: \.summary.completionCallbackInvokedAt
        )
        TableColumn(
            columnTitle(.callbackError),
            value: \.callbackErrorText,
            comparator: .localizedStandard
        ) { item in
            Text(TorrentCoreDisplayFormatter.operatorValue(
                item.summary.completionCallbackLastError
            ))
            .lineLimit(1)
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 300)
        .defaultVisibility(.hidden)
        .customizationID(TorrentCoreMacTorrentColumn.callbackError.id)
    }

    @TableColumnBuilder<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    >
    private func textColumn(
        _ column: TorrentCoreMacTorrentColumn,
        field: TorrentCoreMacTorrentSortField,
        value: KeyPath<TorrentCoreTorrentListItem, String>,
        ideal: CGFloat
    ) -> some TableColumnContent<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    > {
        TableColumn(
            columnTitle(field),
            value: value,
            comparator: .localizedStandard
        ) { item in
            Text(TorrentCoreDisplayFormatter.operatorValue(item[keyPath: value]))
                .lineLimit(1)
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: ideal)
        .defaultVisibility(.hidden)
        .customizationID(column.id)
    }

    @TableColumnBuilder<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    >
    private func dateColumn(
        _ column: TorrentCoreMacTorrentColumn,
        field: TorrentCoreMacTorrentSortField,
        value: KeyPath<TorrentCoreTorrentListItem, Date>
    ) -> some TableColumnContent<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    > {
        TableColumn(columnTitle(field), value: value) { item in
            Text(TorrentCoreDisplayFormatter.timestamp(item[keyPath: value]))
                .monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 165)
        .defaultVisibility(.hidden)
        .customizationID(column.id)
    }

    @TableColumnBuilder<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    >
    private func sortableOptionalDateColumn(
        _ column: TorrentCoreMacTorrentColumn,
        field: TorrentCoreMacTorrentSortField,
        sortValue: KeyPath<TorrentCoreTorrentListItem, Date>,
        value: KeyPath<TorrentCoreTorrentListItem, Date?>
    ) -> some TableColumnContent<
        TorrentCoreTorrentListItem,
        KeyPathComparator<TorrentCoreTorrentListItem>
    > {
        TableColumn(columnTitle(field), value: sortValue) { item in
            Text(TorrentCoreDisplayFormatter.timestamp(item[keyPath: value]))
                .monospacedDigit()
        }
        .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 165)
        .defaultVisibility(.hidden)
        .customizationID(column.id)
    }

    private var paginationBar: some View {
        TorrentCoreMacPaginationBar(
            resultCount: filteredAndSortedItems.count,
            pageIndex: $pageIndex,
            pageSize: pageSizeBinding,
            accessibilityPrefix: "torrents"
        )
    }

    private var emptyTorrentList: some View {
        TorrentCoreMacEmptyResults(items: "Torrents", form: .noRecords, accessibilityIdentifier: "torrents.empty")
    }

    private var noFilterMatches: some View {
        TorrentCoreMacEmptyResults(items: "Torrents", form: .noMatches, accessibilityIdentifier: "torrents.noMatches")
    }

    private var unavailableTorrentList: some View {
        ContentUnavailableView {
            Label(unavailableTitle, systemImage: unavailableSystemImage)
        } description: {
            Text(unavailableMessage)
        } actions: {
            if case .loading = session.torrents.phase {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .accessibilityIdentifier("torrents.unavailable")
    }

    private var allSummaries: [TorrentCoreTorrentSummary] {
        session.torrents.value ?? []
    }

    private var refreshContext: TorrentCoreFeatureContext {
        if isInspectorPresented, let selectedTorrentID {
            return .torrentListAndDetail(selectedTorrentID)
        }
        return .torrents
    }

    private var filteredAndSortedItems: [TorrentCoreTorrentListItem] {
        let categoryFilter: TorrentCoreTorrentCategoryFilter
        if filters.category.isEmpty {
            categoryFilter = .all
        } else if filters.category == Self.uncategorizedFilter {
            categoryFilter = .uncategorized
        } else {
            categoryFilter = .category(filters.category)
        }
        let filter = TorrentCoreTorrentFilter(
            searchText: filters.searchText,
            state: filters.state.isEmpty ? nil : filters.state,
            category: categoryFilter,
            waitReason: filters.reason.isEmpty ? nil : filters.reason
        )
        let items = filter.apply(to: allSummaries).map(TorrentCoreTorrentListItem.init)
        return items.sorted { left, right in
            for descriptor in sortDescriptors {
                let comparison = compare(left, right, using: descriptor)
                if comparison != .orderedSame {
                    return comparison == .orderedAscending
                }
            }
            if sortDescriptors.contains(where: {
                $0.field == .queue || $0.field == .priority || $0.field == .held
            }) {
                return left.name.localizedStandardCompare(right.name) == .orderedAscending
            }
            return false
        }
    }

    private var comparatorOrder: [KeyPathComparator<TorrentCoreTorrentListItem>] {
        sortDescriptors.map { $0.field.comparator(descending: $0.descending) }
    }

    private var tableSortOrder: Binding<[KeyPathComparator<TorrentCoreTorrentListItem>]> {
        Binding(
            get: { comparatorOrder },
            set: { proposed in
                guard let comparator = proposed.first,
                      let field = TorrentCoreMacTorrentSortField.field(
                          for: comparator.keyPath
                      )
                else { return }
                sortDescriptors = [
                    .init(field: field, descending: comparator.order == .reverse),
                ]
            }
        )
    }

    private var currentPage: [TorrentCoreTorrentListItem] {
        TorrentCoreMacTableSupport.page(
            filteredAndSortedItems,
            index: pageIndex,
            size: pageSize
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
                guard TorrentCoreMacTableSupport.pageSizes.contains(newValue) else {
                    return
                }
                storedPageSize = newValue
                pageIndex = 0
                reconcileSelectionWithCurrentPage()
            }
        )
    }

    private var tableSelection: Binding<String?> {
        Binding(
            get: { selectedTorrentID?.uuidString },
            set: { value in
                selectedTorrentID = value.flatMap(UUID.init(uuidString:))
            }
        )
    }

    private var selectedItem: TorrentCoreTorrentListItem? {
        guard let selectedTorrentID,
              let summary = allSummaries.first(where: { $0.torrentID == selectedTorrentID })
        else {
            return nil
        }
        return TorrentCoreTorrentListItem(summary: summary)
    }

    private var canPauseSelected: Bool {
        guard let selectedItem else {
            return false
        }
        return session.canPause(selectedItem.summary)
    }

    private var canResumeSelected: Bool {
        guard let selectedItem else {
            return false
        }
        return session.canResume(selectedItem.summary)
    }

    private var categoryOptions: [String] {
        allSummaries.compactMap(\.categoryKey)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .reduce(into: [String]()) { result, category in
                if !result.contains(where: {
                    $0.localizedCaseInsensitiveCompare(category) == .orderedSame
                }) {
                    result.append(category)
                }
            }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var reasonFilterOptions: [String] {
        Set(allSummaries.map { $0.waitReason?.rawValue ?? "" })
            .sorted { left, right in
                let leftLabel = left.isEmpty ? "Not waiting" : left
                let rightLabel = right.isEmpty ? "Not waiting" : right
                return leftLabel.localizedStandardCompare(rightLabel) == .orderedAscending
            }
    }

    private var sortButton: some View {
        TorrentCoreMacSortButton(
            descriptors: $sortDescriptors,
            defaultDescriptors: Self.defaultSortDescriptors,
            fieldTitle: { $0.title },
            accessibilityIdentifier: "torrents.sort"
        )
    }

    private var columnsMenu: some View {
        TorrentCoreMacColumnsMenu<TorrentCoreMacTorrentColumn, TorrentCoreTorrentListItem>(
            customization: $columnCustomization,
            accessibilityIdentifier: "torrents.columns"
        )
    }

    private var exportMenu: some View {
        TorrentCoreMacExportMenu(
            hasSelection: selectedItem != nil,
            resultCount: filteredAndSortedItems.count,
            exportSelected: { export(.selected) },
            exportAll: { export(.all) },
            accessibilityIdentifier: "torrents.export"
        )
    }

    /// Column title that follows the Text Size setting.
    private func columnTitle(_ field: TorrentCoreMacTorrentSortField) -> Text {
        TorrentCoreMacText.columnTitle(sortHeaderTitle(field), scale: textScale)
    }

    private func sortHeaderTitle(_ field: TorrentCoreMacTorrentSortField) -> String {
        torrentCoreMacSortHeaderTitle(field.title, field: field, descriptors: sortDescriptors)
    }

    private func compare(
        _ left: TorrentCoreTorrentListItem,
        _ right: TorrentCoreTorrentListItem,
        using descriptor: TorrentCoreMacSortDescriptor<TorrentCoreMacTorrentSortField>
    ) -> ComparisonResult {
        switch descriptor.field {
        case .queue, .priority, .held:
            let reasonComparison = left.reason.localizedStandardCompare(right.reason)
            if reasonComparison != .orderedSame {
                return reasonComparison
            }
            let leftValue = queueValue(left, field: descriptor.field)
            let rightValue = queueValue(right, field: descriptor.field)
            return comparableResult(
                leftValue,
                rightValue,
                descending: descriptor.descending
            )
        default:
            return descriptor.field
                .comparator(descending: descriptor.descending)
                .compare(left, right)
        }
    }

    private func queueValue(
        _ item: TorrentCoreTorrentListItem,
        field: TorrentCoreMacTorrentSortField
    ) -> Int {
        switch field {
        case .queue: item.queueSortValue
        case .priority: item.priorityQueueSortValue
        case .held: item.heldQueueSortValue
        default: .min
        }
    }

    private func comparableResult<Value: Comparable>(
        _ left: Value,
        _ right: Value,
        descending: Bool
    ) -> ComparisonResult {
        guard left != right else { return .orderedSame }
        let ascending = left < right
        return ascending != descending ? .orderedAscending : .orderedDescending
    }

    @ViewBuilder
    private func torrentContextMenu(_ item: TorrentCoreTorrentListItem) -> some View {
        Button("Show Details") {
            selectedTorrentID = item.summary.torrentID
            isInspectorPresented = true
            contextChanged()
        }
        if let torrentID = item.summary.torrentID {
            Button("Show History") { showHistory(torrentID) }
            Button("Show Filtered Logs") { showLogs(torrentID) }
        }
        Divider()
        if session.canMakeNext(item.summary) {
            Button("Make Next") { makeNext(item) }
        }
        if session.canHold(item.summary) {
            Button("Hold") { hold(item) }
        }
        if session.canReleaseHold(item.summary) {
            Button("Release Hold") { releaseHold(item) }
        }
        if session.canResumeNext(item.summary) {
            Button("Resume Next") { resumeNext(item) }
        }
        if session.canResumeOnHold(item.summary) {
            Button("Resume on Hold") { resumeOnHold(item) }
        }
    }

    private func clampPageAndReconcileSelection() {
        pageIndex = TorrentCoreMacTableSupport.clampedPageIndex(
            pageIndex,
            count: filteredAndSortedItems.count,
            size: pageSize
        )
        reconcileSelectionWithCurrentPage()
    }

    private func reconcileSelectionWithCurrentPage() {
        guard let selectedTorrentID else { return }
        guard currentPage.contains(where: {
            $0.summary.torrentID == selectedTorrentID
        }) else {
            self.selectedTorrentID = nil
            isInspectorPresented = false
            return
        }
    }

    private func export(_ scope: TorrentCoreMacExportScope) {
        let rows = scope.rows(selected: selectedItem, all: filteredAndSortedItems)
        guard !rows.isEmpty else { return }
        do {
            let fileURL = try TorrentCoreMacTableExport.write(
                headers: Self.exportHeaders,
                rows: rows.map { Self.exportRow($0.summary) },
                fileName: "torrents-\(scope.rawValue)-\(TorrentCoreMacTableExport.timestamp()).csv"
            )
            messages.show(.success, "Exported \(rows.count.formatted()) row\(rows.count == 1 ? "" : "s") to Downloads/\(fileURL.lastPathComponent).")
        } catch {
            messages.show(.error, "Export failed: \(TorrentCoreMacErrorPresenter.message(error))")
        }
    }

    static func exportRow(_ value: TorrentCoreTorrentSummary) -> [String] {
        func yesNo(_ value: Bool) -> String { value ? "Yes" : "No" }
        return [
            value.torrentID?.uuidString ?? "",
            value.name ?? "",
            value.categoryKey ?? "",
            value.state.rawValue,
            String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value.progressPercent),
            String(value.downloadRateBytesPerSecond),
            String(value.uploadRateBytesPerSecond),
            String(value.connectedPeerCount),
            String(value.trackerCount),
            String(value.downloadedBytes),
            value.totalBytes.map(String.init) ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.addedAt),
            TorrentCoreMacTableExport.localTimestamp(value.lastActivityAt),
            TorrentCoreMacTableExport.localTimestamp(value.completedAt),
            value.errorMessage ?? "",
            value.waitReason?.rawValue ?? "",
            value.queuePosition.map(String.init) ?? "",
            value.priorityQueuePosition.map(String.init) ?? "",
            value.heldQueuePosition.map(String.init) ?? "",
            yesNo(value.isQueueHeld),
            yesNo(value.isDownloadYielded),
            TorrentCoreMacTableExport.localTimestamp(value.downloadNoProgressStartedAt),
            TorrentCoreMacTableExport.localTimestamp(value.downloadLastYieldedAt),
            value.completionCallbackState ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.completionCallbackPendingSince),
            TorrentCoreMacTableExport.localTimestamp(value.completionCallbackInvokedAt),
            value.completionCallbackLastError ?? "",
            yesNo(value.canPause),
            yesNo(value.canResume),
            yesNo(value.canRemove),
            yesNo(value.canRefreshMetadata),
            yesNo(value.canRetryCompletionCallback),
            yesNo(value.canMakeNext),
            yesNo(value.canHold),
            yesNo(value.canReleaseHold),
            yesNo(value.canResumeNext),
            yesNo(value.canResumeOnHold),
        ]
    }

    private func yesNo(_ value: Bool) -> String {
        value ? "Yes" : "No"
    }

    private var unavailableTitle: String {
        if case .loading = session.torrents.phase {
            return "Loading Torrents"
        }
        return switch session.connectionState {
        case .noProfile:
            "No TorrentCore Connection"
        case .offline:
            "TorrentCore Offline"
        case .connecting:
            "Connecting"
        case .notConnected, .connected:
            "Torrents Unavailable"
        }
    }

    private var unavailableSystemImage: String {
        if case .loading = session.torrents.phase {
            return "arrow.trianglehead.2.clockwise"
        }
        return switch session.connectionState {
        case .offline:
            "network.slash"
        case .connecting:
            "arrow.trianglehead.2.clockwise"
        case .noProfile, .notConnected, .connected:
            "tray"
        }
    }

    private var unavailableMessage: String {
        if case .loading = session.torrents.phase {
            return "Requesting the current torrent list from TorrentCore."
        }
        return switch session.connectionState {
        case .noProfile:
            "Create or select a connection before loading torrents."
        case let .offline(_, _, message):
            message
        case .connecting:
            "Checking TorrentCore.Service…"
        case .notConnected:
            "Refresh to connect to the selected TorrentCore installation."
        case .connected:
            "TorrentCore did not return a torrent list."
        }
    }

    private func pauseSelected() {
        guard let selectedItem else {
            return
        }
        performAction(successMessage: "Paused \(selectedItem.name).") {
            _ = try await session.pause(selectedItem.summary)
        }
    }

    private func resumeSelected() {
        guard let selectedItem else {
            return
        }
        performAction(successMessage: "Resumed \(selectedItem.name).") {
            _ = try await session.resume(selectedItem.summary)
        }
    }

    private func makeNextSelected() { selectedItem.map(makeNext) }
    private func holdSelected() { selectedItem.map(hold) }
    private func releaseHoldSelected() { selectedItem.map(releaseHold) }
    private func resumeNextSelected() { selectedItem.map(resumeNext) }
    private func resumeOnHoldSelected() { selectedItem.map(resumeOnHold) }

    private func makeNext(_ item: TorrentCoreTorrentListItem) {
        performAction(successMessage: "Made \(item.name) next.") {
            _ = try await session.makeNext(item.summary)
        }
    }

    private func hold(_ item: TorrentCoreTorrentListItem) {
        performAction(successMessage: "Placed \(item.name) on hold.") {
            _ = try await session.hold(item.summary)
        }
    }

    private func releaseHold(_ item: TorrentCoreTorrentListItem) {
        performAction(successMessage: "Released hold for \(item.name).") {
            _ = try await session.releaseHold(item.summary)
        }
    }

    private func resumeNext(_ item: TorrentCoreTorrentListItem) {
        performAction(successMessage: "Resumed \(item.name) next.") {
            _ = try await session.resumeNext(item.summary)
        }
    }

    private func resumeOnHold(_ item: TorrentCoreTorrentListItem) {
        performAction(successMessage: "Resumed \(item.name) on hold.") {
            _ = try await session.resumeOnHold(item.summary)
        }
    }

    private func refreshSelectedMetadata() {
        guard let selectedItem else {
            return
        }
        performAction(successMessage: "Requested metadata refresh for \(selectedItem.name).") {
            _ = try await session.refreshMetadata(selectedItem.summary)
        }
    }

    private func resetSelectedMetadata() {
        guard let selectedItem else {
            return
        }
        performAction(successMessage: "Reset metadata session for \(selectedItem.name).") {
            _ = try await session.resetMetadataSession(selectedItem.summary)
        }
    }

    private func retrySelectedCallback() {
        guard let selectedItem else {
            return
        }
        performAction(successMessage: "Requested callback retry for \(selectedItem.name).") {
            _ = try await session.retryCompletionCallback(selectedItem.summary)
        }
    }

    private func performRemoval(_ removal: PendingRemoval) {
        pendingRemoval = nil
        performAction(
            successMessage: removal.deleteData
                ? "Removed \(removal.item.name) and deleted its data."
                : "Removed \(removal.item.name) from TorrentCore."
        ) {
            _ = try await session.remove(
                removal.item.summary,
                deleteData: removal.deleteData
            )
            selectedTorrentID = nil
            isInspectorPresented = false
            contextChanged()
        }
    }

    private func performAction(
        successMessage: String,
        operation: @escaping @MainActor () async throws -> Void
    ) {
        guard !isActing else {
            return
        }
        isActing = true
        Task {
            defer { isActing = false }
            do {
                try await operation()
                messages.show(.success, successMessage)
            } catch {
                messages.show(.error, TorrentCoreMacErrorPresenter.message(error))
            }
        }
    }

    private static let uncategorizedFilter = "__uncategorized__"
    private static let notWaitingFilter = "__not_waiting"
    static let defaultSortDescriptors = [
        TorrentCoreMacSortDescriptor(field: TorrentCoreMacTorrentSortField.state, descending: false),
        TorrentCoreMacSortDescriptor(field: TorrentCoreMacTorrentSortField.progress, descending: true),
    ]
    private static let legacyDefaultSortDescriptors = [
        TorrentCoreMacSortDescriptor(field: TorrentCoreMacTorrentSortField.name, descending: false),
    ]
    static let exportHeaders = [
        "Torrent ID",
        "Name",
        "Category",
        "State",
        "Progress Percent",
        "Download Rate Bytes Per Second",
        "Upload Rate Bytes Per Second",
        "Connected Peer Count",
        "Tracker Count",
        "Downloaded Bytes",
        "Total Bytes",
        "Added At",
        "Last Activity At",
        "Completed At",
        "Error Message",
        "Wait Reason",
        "Queue Position",
        "Priority Queue Position",
        "Held Queue Position",
        "Is Queue Held",
        "Is Download Yielded",
        "Download No Progress Started At",
        "Download Last Yielded At",
        "Completion Callback State",
        "Completion Callback Pending Since",
        "Completion Callback Invoked At",
        "Completion Callback Last Error",
        "Can Pause",
        "Can Resume",
        "Can Remove",
        "Can Refresh Metadata",
        "Can Retry Completion Callback",
        "Can Make Next",
        "Can Hold",
        "Can Release Hold",
        "Can Resume Next",
        "Can Resume On Hold",
    ]
}

private extension TorrentCoreMacTorrentsView {
    struct PendingRemoval {
        let item: TorrentCoreTorrentListItem
        let deleteData: Bool
    }
}

private struct TorrentCoreMacTorrentInspector: View {
    let session: TorrentCoreFeatureSession
    let selectedItem: TorrentCoreTorrentListItem?
    let isActing: Bool
    let close: () -> Void
    let pause: () -> Void
    let resume: () -> Void
    let makeNext: () -> Void
    let hold: () -> Void
    let releaseHold: () -> Void
    let resumeNext: () -> Void
    let resumeOnHold: () -> Void
    let showPeers: () -> Void
    let showTrackers: () -> Void
    let showHistory: () -> Void
    let showLogs: () -> Void
    let refreshMetadata: () -> Void
    let requestMetadataReset: () -> Void
    let requestCallbackRetry: () -> Void
    let requestRemoval: (Bool) -> Void

    var body: some View {
        Group {
            if let selectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            TorrentCoreMacOverlayTitle(
                                title: TorrentCoreMacOverlayTitle.name(selectedItem.name, or: "Torrent"),
                                subtitle: TorrentCoreMacOverlayTitle.subtitle(
                                    "Torrent",
                                    TorrentCoreDisplayFormatter.state(selectedItem.summary.state)
                                ),
                                help: TorrentCoreHelpCatalog.Torrents.selectedTorrent
                            )
                            Spacer()
                            Button("Close", systemImage: "xmark", action: close)
                                .labelStyle(.iconOnly)
                                .accessibilityIdentifier("inspector.close")
                        }

                        relatedData(selectedItem)

                        TorrentCoreMacPhaseBanner(
                            phase: session.torrentDetail.phase,
                            lastSuccessfulAt: session.torrentDetail.lastSuccessfulAt
                        )

                        fieldGroups(fallback: selectedItem)

                        TorrentCoreMacOverlayActions {
                            actionButton(.pause, "Pause", systemImage: "pause",
                                         help: TorrentCoreHelpCatalog.Torrents.pause.summary,
                                         identifier: "inspector.pause", perform: pause)
                            actionButton(.resume, "Resume", systemImage: "play",
                                         help: TorrentCoreHelpCatalog.Torrents.resume.summary,
                                         identifier: "inspector.resume", perform: resume)
                            actionButton(.makeNext, "Make Next", systemImage: "arrow.up.to.line",
                                         identifier: "inspector.makeNext", perform: makeNext)
                            actionButton(.hold, "Hold", systemImage: "hand.raised",
                                         identifier: "inspector.hold", perform: hold)
                            actionButton(.releaseHold, "Release Hold", systemImage: "hand.raised.slash",
                                         identifier: "inspector.releaseHold", perform: releaseHold)
                            actionButton(.resumeNext, "Resume Next", systemImage: "forward.end",
                                         identifier: "inspector.resumeNext", perform: resumeNext)
                            actionButton(.resumeOnHold, "Resume on Hold", systemImage: "play.circle",
                                         identifier: "inspector.resumeOnHold", perform: resumeOnHold)
                            actionButton(.refreshMetadata, "Refresh Metadata", systemImage: "arrow.clockwise",
                                         help: TorrentCoreHelpCatalog.Torrents.refreshMetadata.summary,
                                         identifier: "inspector.refreshMetadata", perform: refreshMetadata)
                            actionButton(.resetMetadataSession, "Reset Metadata Session",
                                         systemImage: "arrow.counterclockwise",
                                         help: TorrentCoreHelpCatalog.Torrents.resetMetadata.summary,
                                         identifier: "inspector.resetMetadata", perform: requestMetadataReset)
                            actionButton(.retryCompletionCallback, "Retry Completion Callback",
                                         systemImage: "arrow.uturn.right",
                                         help: TorrentCoreHelpCatalog.Torrents.retryCallback.summary,
                                         identifier: "inspector.retryCallback", perform: requestCallbackRetry)
                        }

                        TorrentCoreMacOverlayActions(title: "Remove") {
                            actionButton(.remove, "Remove from TorrentCore", systemImage: "minus.circle",
                                         help: TorrentCoreHelpCatalog.Torrents.remove.summary,
                                         identifier: "inspector.remove", role: .destructive) {
                                requestRemoval(false)
                            }
                            actionButton(.remove, "Remove & Delete Data", systemImage: "trash",
                                         help: TorrentCoreHelpCatalog.Torrents.deleteData.summary,
                                         identifier: "inspector.deleteData", role: .destructive) {
                                requestRemoval(true)
                            }
                        }
                    }
                    .padding(16)
                }
                .accessibilityIdentifier("torrents.inspector.content")
            } else {
                ContentUnavailableView(
                    "No Torrent Selected",
                    systemImage: "sidebar.trailing",
                    description: Text("Select one torrent to inspect its details.")
                )
            }
        }
    }

    /// Links to the torrent's related views (UI-001 slice 9, TUI-016, TUI-034).
    private func relatedData(_ item: TorrentCoreTorrentListItem) -> some View {
        let hasTorrentID = item.summary.torrentID != nil
        let isConnected = session.connectionState.isConnected
        let offline = TorrentCoreFeatureActionError.offline.errorDescription ?? ""
        return TorrentCoreMacRelatedData {
            Button("Peers", systemImage: "person.2", action: showPeers)
                .disabled(!hasTorrentID || !isConnected)
                .torrentCoreHelp(isConnected ? TorrentCoreHelpCatalog.Torrents.peers.summary : offline)
                .accessibilityIdentifier("inspector.peers")
            Button("Trackers", systemImage: "antenna.radiowaves.left.and.right", action: showTrackers)
                .disabled(!hasTorrentID || !isConnected)
                .torrentCoreHelp(isConnected ? TorrentCoreHelpCatalog.Torrents.trackers.summary : offline)
                .accessibilityIdentifier("inspector.trackers")
            Button("History", systemImage: "clock", action: showHistory)
                .disabled(!hasTorrentID)
                .accessibilityIdentifier("inspector.history")
            Button("Logs", systemImage: "doc.text", action: showLogs)
                .disabled(!hasTorrentID)
                .accessibilityIdentifier("inspector.logs")
        }
    }

    /// An action button that stays visible; greyed, its hover note says why (UI-001 slice 9, TUI-016, B-18).
    private func actionButton(
        _ action: TorrentCoreTorrentAction,
        _ title: String,
        systemImage: String,
        help: String? = nil,
        identifier: String,
        role: ButtonRole? = nil,
        perform: @escaping () -> Void
    ) -> some View {
        let torrent = selectedItem?.summary
        let isAvailable = torrent.map { session.isActionAvailable(action, for: $0, isActing: isActing) } ?? false
        let reason = torrent.flatMap { session.unavailableReason(action, for: $0, isActing: isActing) }
        return Button(role: role, action: perform) {
            Label(title, systemImage: systemImage)
        }
        .disabled(!isAvailable)
        .torrentCoreHelp(isAvailable ? (help ?? "") : (reason ?? help ?? ""))
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func fieldGroups(fallback: TorrentCoreTorrentListItem) -> some View {
        let detail = session.torrentDetail.value
        let summary = fallback.summary
        TorrentCoreMacOverlayGroup(title: "Torrent") {
            TorrentCoreMacOverlayFields {
                TorrentCoreMacOverlayField(
                    "Category",
                    TorrentCoreDisplayFormatter.category(summary.categoryKey)
                )
                TorrentCoreMacOverlayField(
                    "Added",
                    TorrentCoreDisplayFormatter.timestamp(detail?.addedAt ?? summary.addedAt)
                )
                TorrentCoreMacOverlayField(
                    "Completed",
                    TorrentCoreDisplayFormatter.timestamp(detail?.completedAt ?? summary.completedAt)
                )
                TorrentCoreMacOverlayField(
                    "Error",
                    TorrentCoreDisplayFormatter.operatorValue(detail?.errorMessage ?? summary.errorMessage)
                )
                TorrentCoreMacOverlayCopyableField(
                    "Info Hash",
                    detail?.infoHash,
                    accessibilityIdentifier: "torrents.copyInfoHash"
                )
                TorrentCoreMacOverlayCopyableField(
                    "Torrent ID",
                    summary.torrentID?.uuidString,
                    accessibilityIdentifier: "torrents.copyTorrentID"
                )
            }
        }
        TorrentCoreMacOverlayGroup(title: "Transfer") {
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: summary.progressPercent, total: 100)
                Text(TorrentCoreDisplayFormatter.percent(summary.progressPercent))
                    .torrentCoreFont(.headline)
                    .monospacedDigit()
            }
            TorrentCoreMacOverlayFields {
                TorrentCoreMacOverlayField(
                    "Downloaded",
                    TorrentCoreDisplayFormatter.bytes(detail?.downloadedBytes ?? summary.downloadedBytes)
                )
                TorrentCoreMacOverlayField(
                    "Total Size",
                    TorrentCoreDisplayFormatter.bytes(detail?.totalBytes ?? summary.totalBytes)
                )
                TorrentCoreMacOverlayField(
                    "Download",
                    TorrentCoreDisplayFormatter.rate(
                        detail?.downloadRateBytesPerSecond ?? summary.downloadRateBytesPerSecond
                    )
                )
                TorrentCoreMacOverlayField(
                    "Upload",
                    TorrentCoreDisplayFormatter.rate(
                        detail?.uploadRateBytesPerSecond ?? summary.uploadRateBytesPerSecond
                    )
                )
                TorrentCoreMacOverlayField(
                    "Peers",
                    (detail?.connectedPeerCount ?? summary.connectedPeerCount).formatted()
                )
                TorrentCoreMacOverlayField(
                    "Trackers",
                    (detail?.trackerCount ?? summary.trackerCount).formatted()
                )
                TorrentCoreMacOverlayField(
                    "Last Activity",
                    TorrentCoreDisplayFormatter.timestamp(detail?.lastActivityAt ?? summary.lastActivityAt)
                )
            }
        }
        TorrentCoreMacOverlayGroup(title: "Queue") {
            TorrentCoreMacOverlayFields {
                TorrentCoreMacOverlayField(
                    "Reason",
                    TorrentCoreDisplayFormatter.waitReason(detail?.waitReason ?? summary.waitReason)
                )
                TorrentCoreMacOverlayField(
                    "Queue #",
                    (detail?.queuePosition ?? summary.queuePosition)?.formatted()
                        ?? TorrentCoreDisplayFormatter.missing
                )
                TorrentCoreMacOverlayField(
                    "Priority #",
                    (detail?.priorityQueuePosition ?? summary.priorityQueuePosition)?.formatted()
                        ?? TorrentCoreDisplayFormatter.missing
                )
                TorrentCoreMacOverlayField(
                    "Held #",
                    (detail?.heldQueuePosition ?? summary.heldQueuePosition)?.formatted()
                        ?? TorrentCoreDisplayFormatter.missing
                )
                TorrentCoreMacOverlayField(
                    "Queue Held",
                    (detail?.isQueueHeld ?? summary.isQueueHeld) ? "Yes" : "No"
                )
                TorrentCoreMacOverlayField(
                    "Download Yielded",
                    (detail?.isDownloadYielded ?? summary.isDownloadYielded) ? "Yes" : "No"
                )
                TorrentCoreMacOverlayField(
                    "Last Yielded",
                    TorrentCoreDisplayFormatter.timestamp(
                        detail?.downloadLastYieldedAt ?? summary.downloadLastYieldedAt
                    )
                )
                TorrentCoreMacOverlayField(
                    "No Progress Since",
                    TorrentCoreDisplayFormatter.timestamp(
                        detail?.downloadNoProgressStartedAt ?? summary.downloadNoProgressStartedAt
                    )
                )
            }
        }
        TorrentCoreMacOverlayGroup(title: "Completion Callback") {
            TorrentCoreMacOverlayFields {
                TorrentCoreMacOverlayField(
                    "Callback",
                    TorrentCoreDisplayFormatter.operatorValue(
                        detail?.completionCallbackStateLabel ?? summary.completionCallbackStateLabel
                    )
                )
                TorrentCoreMacOverlayField(
                    "Callback Pending Since",
                    TorrentCoreDisplayFormatter.timestamp(
                        detail?.completionCallbackPendingSince ?? summary.completionCallbackPendingSince
                    )
                )
                TorrentCoreMacOverlayField(
                    "Callback Invoked",
                    TorrentCoreDisplayFormatter.timestamp(
                        detail?.completionCallbackInvokedAt ?? summary.completionCallbackInvokedAt
                    )
                )
                TorrentCoreMacOverlayField(
                    "Callback Error",
                    TorrentCoreDisplayFormatter.operatorValue(
                        detail?.completionCallbackLastError ?? summary.completionCallbackLastError
                    )
                )
            }
        }
    }
}

enum TorrentCoreMacMagnetValidation {
    static let guidance = "Enter a valid magnet link that begins with magnet:? and includes an xt value."

    static func isValid(_ value: String) -> Bool {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedValue.lowercased().hasPrefix("magnet:?"),
              let components = URLComponents(string: trimmedValue),
              components.scheme?.lowercased() == "magnet"
        else {
            return false
        }

        return components.queryItems?.contains { queryItem in
            queryItem.name.lowercased() == "xt"
                && queryItem.value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        } == true
    }
}

struct TorrentCoreMacAddMagnetView: View {
    @Environment(\.dismiss) private var dismiss

    let session: TorrentCoreFeatureSession
    let added: (UUID?) -> Void

    @State private var magnetURI = ""
    @State private var selectedCategoryKey: String?
    /// Set once the operator picks a category, so the `TV` start no longer applies.
    @State private var hasChosenCategory = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var isMagnetURIFieldFocused: Bool

    var body: some View {
        // A labelled form with a close button (UI-001 slice 10, TUI-023).
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Add Magnet")
                    .torrentCoreFont(.title2, weight: .semibold)
                Spacer()
                Button("Close", systemImage: "xmark") {
                    dismiss()
                }
                .labelStyle(.iconOnly)
                .keyboardShortcut(.cancelAction)
                .disabled(isSubmitting)
                .help("Close")
                .accessibilityIdentifier("addMagnet.close")
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("Category")
                        .gridColumnAlignment(.trailing)
                    Picker("Category", selection: categorySelection) {
                        Text("Uncategorized").tag(String?.none)
                        ForEach(enabledCategories, id: \.key) { category in
                            Text(category.displayName ?? category.key ?? "Category")
                                .tag(category.key)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("addMagnet.category")
                }
                GridRow(alignment: .top) {
                    Text("Magnet URI")
                    TextEditor(text: $magnetURI)
                        .torrentCoreFont(.body, monospaced: true)
                        .frame(minHeight: 130)
                        .focused($isMagnetURIFieldFocused)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(.separator)
                        }
                        .accessibilityLabel("Magnet URI")
                        .accessibilityIdentifier("addMagnet.uri")
                }
            }

            categoryStatus

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(TorrentCoreMacTheme.error)
                    .accessibilityIdentifier("addMagnet.error")
            } else if showsMagnetGuidance {
                Label(TorrentCoreMacMagnetValidation.guidance, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(TorrentCoreMacTheme.error)
                    .accessibilityIdentifier("addMagnet.validation")
            }

            HStack {
                Spacer()

                Button("Add Magnet", systemImage: "plus.circle") {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(
                    isSubmitting
                        || !session.canAddMagnet()
                        || validatedMagnetURI == nil
                )
                .accessibilityIdentifier("addMagnet.submit")
            }
        }
        .padding(22)
        .frame(width: 620)
        .interactiveDismissDisabled(isSubmitting)
        .onAppear {
            isMagnetURIFieldFocused = true
        }
        .onChange(of: magnetURI) {
            errorMessage = nil
        }
        .onAppear(perform: startOnTVCategory)
        .onChange(of: enabledCategories.compactMap(\.key)) {
            startOnTVCategory()
        }
        .task(id: session.activeProfile?.id) {
            guard session.activeProfile != nil else {
                return
            }
            await session.refresh(.addMagnet)
        }
    }

    @ViewBuilder
    private var categoryStatus: some View {
        switch session.categories.phase {
        case .loading where session.categories.value == nil:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Loading categories…")
            }
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("addMagnet.categories.loading")
        case .stale where session.categories.value == nil:
            Label(
                "Categories could not be loaded. You can still add the torrent as Uncategorized.",
                systemImage: "exclamationmark.triangle"
            )
            .foregroundStyle(TorrentCoreMacTheme.warning)
            .accessibilityIdentifier("addMagnet.categories.unavailable")
        case .stale:
            Label(
                "Categories could not be updated. Showing the last available values.",
                systemImage: "exclamationmark.triangle"
            )
            .foregroundStyle(TorrentCoreMacTheme.warning)
            .accessibilityIdentifier("addMagnet.categories.stale")
        case .idle, .loading, .current:
            EmptyView()
        }
    }

    private var categorySelection: Binding<String?> {
        Binding(
            get: { selectedCategoryKey },
            set: {
                selectedCategoryKey = $0
                hasChosenCategory = true
            }
        )
    }

    /// Category starts on the enabled `TV` category, else Uncategorized (UI-001 slice 10, TUI-023).
    private func startOnTVCategory() {
        guard !hasChosenCategory else { return }
        selectedCategoryKey = enabledCategories.contains { $0.key == Self.startCategoryKey }
            ? Self.startCategoryKey
            : nil
    }

    private static let startCategoryKey = "TV"

    private var validatedMagnetURI: String? {
        let trimmedMagnet = magnetURI.trimmingCharacters(in: .whitespacesAndNewlines)
        return TorrentCoreMacMagnetValidation.isValid(trimmedMagnet) ? trimmedMagnet : nil
    }

    private var showsMagnetGuidance: Bool {
        !magnetURI.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && validatedMagnetURI == nil
    }

    private var enabledCategories: [TorrentCoreCategory] {
        (session.categories.value ?? [])
            .filter { $0.enabled && $0.key?.isEmpty == false }
            .sorted {
                if $0.sortOrder == $1.sortOrder {
                    return ($0.displayName ?? $0.key ?? "")
                        .localizedCaseInsensitiveCompare(
                            $1.displayName ?? $1.key ?? ""
                        ) == .orderedAscending
                }
                return $0.sortOrder < $1.sortOrder
            }
    }

    private func submit() {
        guard let validatedMagnetURI else {
            errorMessage = TorrentCoreMacMagnetValidation.guidance
            return
        }

        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                let detail = try await session.addMagnet(
                    validatedMagnetURI,
                    categoryKey: selectedCategoryKey
                )
                added(detail.torrentID)
                dismiss()
            } catch {
                errorMessage = TorrentCoreMacErrorPresenter.message(error)
            }
        }
    }
}
