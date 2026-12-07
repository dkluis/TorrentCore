import Foundation
import SwiftUI
import TorrentCoreAPI
import TorrentCoreFeatures

private struct TorrentCoreMacLogTableItem: Identifiable {
    let log: TorrentCoreActivityLogEntry

    var id: Int64 { log.logEntryID }
    var occurredAt: Date { log.occurredAt }
    var level: String { log.level ?? TorrentCoreDisplayFormatter.missing }
    var category: String { TorrentCoreDisplayFormatter.codeWords(log.category) }
    var eventType: String { log.eventType ?? TorrentCoreDisplayFormatter.missing }
    var message: String { log.message ?? TorrentCoreDisplayFormatter.missing }
    var logEntryID: Int64 { log.logEntryID }
    var torrentID: String { log.torrentID?.uuidString ?? "" }
    var serviceInstanceID: String { log.serviceInstanceID?.uuidString ?? "" }
    var traceID: String { log.traceID ?? "" }
    var detailsJSON: String { log.detailsJSON ?? "" }
}

enum TorrentCoreMacLogSortField: String, CaseIterable, Codable, Identifiable {
    case occurredAt
    case level
    case category
    case eventType
    case message
    case logEntryID
    case torrentID
    case serviceInstanceID
    case traceID
    case detailsJSON

    var id: Self { self }

    var title: String {
        switch self {
        case .occurredAt: "When"
        case .level: "Level"
        case .category: "Category"
        case .eventType: "Event"
        case .message: "Message"
        case .logEntryID: "Log ID"
        case .torrentID: "Torrent ID"
        case .serviceInstanceID: "Service Instance ID"
        case .traceID: "Trace ID"
        case .detailsJSON: "Details JSON"
        }
    }

    fileprivate func comparator(descending: Bool) -> KeyPathComparator<TorrentCoreMacLogTableItem> {
        let order: SortOrder = descending ? .reverse : .forward
        return switch self {
        case .occurredAt:
            KeyPathComparator(\.occurredAt, order: order)
        case .level:
            KeyPathComparator(\.level, comparator: .localizedStandard, order: order)
        case .category:
            KeyPathComparator(\.category, comparator: .localizedStandard, order: order)
        case .eventType:
            KeyPathComparator(\.eventType, comparator: .localizedStandard, order: order)
        case .message:
            KeyPathComparator(\.message, comparator: .localizedStandard, order: order)
        case .logEntryID:
            KeyPathComparator(\.logEntryID, order: order)
        case .torrentID:
            KeyPathComparator(\.torrentID, comparator: .localizedStandard, order: order)
        case .serviceInstanceID:
            KeyPathComparator(\.serviceInstanceID, comparator: .localizedStandard, order: order)
        case .traceID:
            KeyPathComparator(\.traceID, comparator: .localizedStandard, order: order)
        case .detailsJSON:
            KeyPathComparator(\.detailsJSON, comparator: .localizedStandard, order: order)
        }
    }

    fileprivate static func field(for keyPath: PartialKeyPath<TorrentCoreMacLogTableItem>) -> Self? {
        switch keyPath {
        case \TorrentCoreMacLogTableItem.occurredAt: .occurredAt
        case \TorrentCoreMacLogTableItem.level: .level
        case \TorrentCoreMacLogTableItem.category: .category
        case \TorrentCoreMacLogTableItem.eventType: .eventType
        case \TorrentCoreMacLogTableItem.message: .message
        case \TorrentCoreMacLogTableItem.logEntryID: .logEntryID
        case \TorrentCoreMacLogTableItem.torrentID: .torrentID
        case \TorrentCoreMacLogTableItem.serviceInstanceID: .serviceInstanceID
        case \TorrentCoreMacLogTableItem.traceID: .traceID
        case \TorrentCoreMacLogTableItem.detailsJSON: .detailsJSON
        default: nil
        }
    }
}

private enum TorrentCoreMacLogColumn: String, CaseIterable, Identifiable, TorrentCoreMacTableColumn {
    case when, level, category, event, message
    case logEntryID, torrentID, serviceInstanceID, traceID, detailsJSON

    var id: String { rawValue }
    var title: String {
        switch self {
        case .when: "When"
        case .level: "Level"
        case .category: "Category"
        case .event: "Event"
        case .message: "Message"
        case .logEntryID: "Log ID"
        case .torrentID: "Torrent ID"
        case .serviceInstanceID: "Service Instance ID"
        case .traceID: "Trace ID"
        case .detailsJSON: "Details JSON"
        }
    }
    var canHide: Bool { self != .message }
    var isDefaultVisible: Bool {
        switch self {
        case .when, .level, .category, .event, .message:
            true
        default:
            false
        }
    }
}

/// Logs' filters (UI-001 slice 6). The shell holds the applied filters; Search copies the edited fields into them.
/// Logs load by date range with no row limit (TUI-030); Search text filters the loaded rows in the app.
struct TorrentCoreMacLogFilters: TorrentCoreMacSavedFilters {
    static let storageKey = "TorrentCore.Mac.Logs.Filters.v1"

    var searchText = ""
    var level: TorrentCoreActivityLogLevel?
    var category = ""
    var eventType = ""
    var torrentID = ""
    var serviceInstanceID = ""
    var range = TorrentCoreMacDateTimeRange()

    /// Reset Filters: today, from `00:00:00` to `23:59:59`.
    static func defaultFilters() -> Self { .init(range: .today()) }

    static func unsaved(defaults: UserDefaults) -> Self { defaultFilters() }

    var trimmedSearchText: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var query: TorrentCoreLogQuery {
        TorrentCoreLogQuery(
            take: TorrentCoreLogQuery.allRows,
            level: level,
            category: Self.normalized(category),
            eventType: Self.normalized(eventType),
            torrentID: UUID(uuidString: torrentID.trimmingCharacters(in: .whitespacesAndNewlines)),
            serviceInstanceID: UUID(
                uuidString: serviceInstanceID.trimmingCharacters(in: .whitespacesAndNewlines)
            ),
            fromUTC: range.fromBound(),
            toUTC: range.toBound()
        )
    }

    private static func normalized(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

struct TorrentCoreMacLogsView: View {
    @Environment(\.torrentCoreTextScale) private var textScale

    let session: TorrentCoreFeatureSession
    @Binding var filters: TorrentCoreMacLogFilters
    @Binding var pageIndex: Int
    @Binding var selectedLogID: Int64?
    @Binding var isInspectorPresented: Bool
    let contextChanged: () -> Void
    let showTorrent: (UUID) -> Void
    let showHistory: (UUID) -> Void

    @AppStorage("TorrentCore.Mac.Logs.PageSize.v1")
    private var storedPageSize = TorrentCoreMacTableSupport.defaultPageSize
    @AppStorage("TorrentCore.Mac.Logs.Sort.v2") private var storedSort = ""
    @AppStorage("TorrentCore.Mac.Logs.Columns.v1")
    private var columnCustomization =
        TableColumnCustomization<TorrentCoreMacLogTableItem>()
    @AppStorage("TorrentCore.Mac.Logs.OverlayWidth.v1") private var overlayWidth = 420.0

    /// The fields as edited; Search applies them.
    @State private var draft: TorrentCoreMacLogFilters
    @State private var isDeleteConfirmationPresented = false
    @State private var actionMessage: String?
    @State private var actionError: String?
    @State private var sortDescriptors: [
        TorrentCoreMacSortDescriptor<TorrentCoreMacLogSortField>
    ]
    @State private var notice: TorrentCoreMacNotice?

    init(
        session: TorrentCoreFeatureSession,
        filters: Binding<TorrentCoreMacLogFilters>,
        pageIndex: Binding<Int>,
        selectedLogID: Binding<Int64?>,
        isInspectorPresented: Binding<Bool>,
        contextChanged: @escaping () -> Void,
        showTorrent: @escaping (UUID) -> Void,
        showHistory: @escaping (UUID) -> Void
    ) {
        self.session = session
        _filters = filters
        _pageIndex = pageIndex
        _selectedLogID = selectedLogID
        _isInspectorPresented = isInspectorPresented
        self.contextChanged = contextChanged
        self.showTorrent = showTorrent
        self.showHistory = showHistory
        _draft = State(initialValue: filters.wrappedValue)
        let defaults = UserDefaults.standard
        let stored = defaults.string(forKey: "TorrentCore.Mac.Logs.Sort.v2") ?? ""
        let storedField = defaults.string(forKey: "TorrentCore.Mac.Logs.SortField.v1")
        let field = TorrentCoreMacLogSortField(rawValue: storedField ?? "")
            ?? .occurredAt
        let descending = defaults.object(
            forKey: "TorrentCore.Mac.Logs.SortDescending.v1"
        ) as? Bool ?? true
        _sortDescriptors = State(
            initialValue: TorrentCoreMacSortStorage.decode(
                stored,
                as: TorrentCoreMacLogSortField.self
            ) ?? [.init(field: field, descending: descending)]
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()

            TorrentCoreMacPhaseBanner(
                phase: session.logs.phase,
                lastSuccessfulAt: session.logs.lastSuccessfulAt
            )
            .padding(.horizontal, 12)
            .padding(.top, 8)

            if session.logs.value == nil {
                ContentUnavailableView {
                    Label(unavailableTitle, systemImage: unavailableSystemImage)
                } description: {
                    Text(unavailableMessage)
                } actions: {
                    if case .loading = session.logs.phase {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            } else if sortedLogItems.isEmpty {
                TorrentCoreMacEmptyResults(
                    items: "Log Entries",
                    form: hasAppliedFiltersOrSearch ? .noMatches : .noRecords,
                    accessibilityIdentifier: "logs.empty"
                )
            } else {
                logTable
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
            logInspector
        }
        .torrentCoreToast(notice: $notice)
        .onChange(of: selectedLogID) { _, value in
            isInspectorPresented = value != nil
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
        .onChange(of: session.logs.value) { _, _ in
            clampPageAndReconcileSelection()
        }
        .onChange(of: sortDescriptors) { _, descriptors in
            storedSort = TorrentCoreMacSortStorage.encode(descriptors)
            pageIndex = 0
            reconcileSelectionWithCurrentPage()
        }
        .confirmationDialog(
            "Delete Orphaned Torrent Logs?",
            isPresented: $isDeleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Delete Orphaned Logs", role: .destructive) {
                deleteOrphanedLogs()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Delete log entries associated with torrents that no longer have a current or historical torrent record? Other service logs are kept."
            )
        }
        .alert(
            "Log Action Failed",
            isPresented: Binding(
                get: { actionError != nil },
                set: { if !$0 { actionError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "TorrentCore could not complete the log action.")
        }
        .overlay(alignment: .bottom) {
            if let actionMessage {
                Text(actionMessage)
                    .padding(10)
                    .background(.regularMaterial, in: Capsule())
                    .padding()
                    .onTapGesture { self.actionMessage = nil }
            }
        }
        .task(id: session.activeProfile?.id) {
            await session.refreshActivityLogFilterOptions()
        }
        .torrentCoreRefreshWhileVisible(
            session: session,
            context: .logs(query)
        )
    }

    /// Labels above the fields; Search · Clear Filters · Reset Filters right after the last field, then Delete
    /// Orphaned set apart at the end (B-09).
    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                TorrentCoreMacFilterField(title: "Search", help: TorrentCoreHelpCatalog.Logs.searchMessage) {
                    TextField("Search loaded logs", text: $draft.searchText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 180)
                }
                TorrentCoreMacFilterField(
                    title: TorrentCoreHelpCatalog.Logs.level.label,
                    help: TorrentCoreHelpCatalog.Logs.level
                ) {
                    Picker("Level", selection: $draft.level) {
                        Text("All Levels").tag(TorrentCoreActivityLogLevel?.none)
                        // The Service sends the levels (UI-001 A-01); Native keeps no list of its own.
                        ForEach(session.allowedValues.value?.logLevels ?? []) { level in
                            Text(level.name).tag(TorrentCoreActivityLogLevel?.some(level.level))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }
                TorrentCoreMacFilterField(
                    title: TorrentCoreHelpCatalog.Logs.category.label,
                    help: TorrentCoreHelpCatalog.Logs.category
                ) {
                    Picker("Category", selection: $draft.category) {
                        Text("All Categories").tag("")
                        ForEach(logCategoryOptions, id: \.self) {
                            Text(TorrentCoreDisplayFormatter.codeWords($0)).tag($0)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                }
                TorrentCoreMacFilterField(
                    title: TorrentCoreHelpCatalog.Logs.eventType.label,
                    help: TorrentCoreHelpCatalog.Logs.eventType
                ) {
                    Picker("Event Type", selection: $draft.eventType) {
                        Text("All Event Types").tag("")
                        ForEach(logEventTypeOptions, id: \.self) {
                            Text($0).tag($0)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }
                Spacer(minLength: 0)
            }

            HStack(alignment: .bottom, spacing: 10) {
                TorrentCoreMacFilterField(
                    title: TorrentCoreHelpCatalog.Logs.torrentID.label,
                    help: TorrentCoreHelpCatalog.Logs.torrentID
                ) {
                    TextField("Torrent ID", text: $draft.torrentID)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
                TorrentCoreMacFilterField(
                    title: TorrentCoreHelpCatalog.Logs.serviceInstanceID.label,
                    help: TorrentCoreHelpCatalog.Logs.serviceInstanceID
                ) {
                    TextField("Service instance ID", text: $draft.serviceInstanceID)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
                TorrentCoreMacFilterField(title: "From", help: TorrentCoreHelpCatalog.Logs.fromDateTime) {
                    TorrentCoreMacDateTimeFilter(
                        date: $draft.range.fromDate,
                        time: $draft.range.fromTime,
                        bound: .from,
                        accessibilityLabel: "From"
                    )
                }
                TorrentCoreMacFilterField(title: "To", help: TorrentCoreHelpCatalog.Logs.toDateTime) {
                    TorrentCoreMacDateTimeFilter(
                        date: $draft.range.toDate,
                        time: $draft.range.toTime,
                        bound: .to,
                        accessibilityLabel: "To"
                    )
                }
                TorrentCoreMacFilterButtons(
                    accessibilityPrefix: "logs",
                    search: applyFilters,
                    clear: clearFilters,
                    reset: resetFilters
                )

                Button(role: .destructive) {
                    isDeleteConfirmationPresented = true
                } label: {
                    Label("Delete Orphaned", systemImage: "trash")
                }
                .disabled(!session.connectionState.isConnected || session.activeMutation != nil)
                .help(TorrentCoreHelpCatalog.Logs.deleteOrphaned.summary)
                .padding(.leading, 24)

                Spacer(minLength: 0)
            }
        }
        .padding(12)
    }

    private var logTable: some View {
        Table(
            currentPage,
            selection: $selectedLogID,
            sortOrder: tableSortOrder,
            columnCustomization: $columnCustomization
        ) {
            TableColumn(columnTitle(.occurredAt), value: \.occurredAt) {
                Text(TorrentCoreDisplayFormatter.timestamp($0.log.occurredAt))
                    .monospacedDigit()
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 175)
            .defaultVisibility(.visible)
            .customizationID("when")

            TableColumn(columnTitle(.level), value: \.level, comparator: .localizedStandard) {
                Text($0.level)
                    .foregroundStyle(color(for: $0.log.level))
                    .accessibilityIdentifier("logs.row")
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 110)
            .defaultVisibility(.visible)
            .customizationID("level")

            TableColumn(columnTitle(.category), value: \.category, comparator: .localizedStandard) {
                Text($0.category)
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 155)
            .defaultVisibility(.visible)
            .customizationID("category")

            TableColumn(
                columnTitle(.eventType),
                value: \.eventType,
                comparator: .localizedStandard
            ) { item in
                Text(item.eventType)
                    .lineLimit(1)
                    .contextMenu {
                        Button("Inspect Log") {
                            selectedLogID = item.log.logEntryID
                        }
                        if let torrentID = item.log.torrentID {
                            Button("Show Torrent") {
                                showTorrent(torrentID)
                            }
                            Button("Show History") {
                                showHistory(torrentID)
                            }
                        }
                    }
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 230)
            .defaultVisibility(.visible)
            .customizationID("event")

            TableColumn(columnTitle(.message), value: \.message, comparator: .localizedStandard) {
                Text($0.message)
                    .lineLimit(1)
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 520)
            .defaultVisibility(.visible)
            .disabledCustomizationBehavior(.visibility)
            .customizationID("message")

            TableColumn(columnTitle(.logEntryID), value: \.logEntryID) {
                Text($0.logEntryID.formatted()).monospacedDigit()
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 100)
            .defaultVisibility(.hidden)
            .customizationID("logEntryID")

            TableColumn(columnTitle(.torrentID), value: \.torrentID, comparator: .localizedStandard) {
                Text(TorrentCoreDisplayFormatter.operatorValue($0.log.torrentID?.uuidString))
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 285)
            .defaultVisibility(.hidden)
            .customizationID("torrentID")

            TableColumn(
                columnTitle(.serviceInstanceID),
                value: \.serviceInstanceID,
                comparator: .localizedStandard
            ) {
                Text(TorrentCoreDisplayFormatter.operatorValue($0.log.serviceInstanceID?.uuidString))
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 285)
            .defaultVisibility(.hidden)
            .customizationID("serviceInstanceID")

            TableColumn(columnTitle(.traceID), value: \.traceID, comparator: .localizedStandard) {
                Text(TorrentCoreDisplayFormatter.operatorValue($0.log.traceID))
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 240)
            .defaultVisibility(.hidden)
            .customizationID("traceID")

            TableColumn(columnTitle(.detailsJSON), value: \.detailsJSON, comparator: .localizedStandard) {
                Text(TorrentCoreDisplayFormatter.operatorValue($0.log.detailsJSON))
                    .torrentCoreFont(.body, monospaced: true)
                    .lineLimit(1)
            }
            .width(min: TorrentCoreMacTableColumnSizing.minimumWidth, ideal: 420)
            .defaultVisibility(.hidden)
            .customizationID("detailsJSON")
        }
        .accessibilityIdentifier("logs.table")
    }

    private var paginationBar: some View {
        TorrentCoreMacPaginationBar(
            resultCount: sortedLogItems.count,
            pageIndex: $pageIndex,
            pageSize: pageSizeBinding,
            accessibilityPrefix: "logs"
        )
    }

    private var sortButton: some View {
        TorrentCoreMacSortButton(
            descriptors: $sortDescriptors,
            defaultDescriptors: Self.defaultSortDescriptors,
            fieldTitle: { $0.title },
            accessibilityIdentifier: "logs.sort"
        )
    }

    private var columnsMenu: some View {
        TorrentCoreMacColumnsMenu<TorrentCoreMacLogColumn, TorrentCoreMacLogTableItem>(
            customization: $columnCustomization,
            accessibilityIdentifier: "logs.columns"
        )
    }

    private var exportMenu: some View {
        TorrentCoreMacExportMenu(
            hasSelection: selectedLog != nil,
            resultCount: sortedLogItems.count,
            exportSelected: { export(.selected) },
            exportAll: { export(.all) },
            accessibilityIdentifier: "logs.export"
        )
    }

    /// Column title that follows the Text Size setting.
    private func columnTitle(_ field: TorrentCoreMacLogSortField) -> Text {
        TorrentCoreMacText.columnTitle(sortHeaderTitle(field), scale: textScale)
    }

    private func sortHeaderTitle(_ field: TorrentCoreMacLogSortField) -> String {
        torrentCoreMacSortHeaderTitle(field.title, field: field, descriptors: sortDescriptors)
    }

    private func export(_ scope: TorrentCoreMacExportScope) {
        let logs = scope.rows(
            selected: selectedLog,
            all: sortedLogItems.map(\.log)
        )
        guard !logs.isEmpty else { return }
        do {
            let fileURL = try TorrentCoreMacTableExport.write(
                headers: Self.exportHeaders,
                rows: logs.map(Self.exportRow),
                fileName: "logs-\(scope.rawValue)-\(TorrentCoreMacTableExport.timestamp()).csv"
            )
            notice = .init(
                kind: .success,
                message: "Exported \(logs.count.formatted()) row\(logs.count == 1 ? "" : "s") to Downloads/\(fileURL.lastPathComponent)."
            )
        } catch {
            notice = .init(
                kind: .error,
                message: "Export failed: \(TorrentCoreMacErrorPresenter.message(error))"
            )
        }
    }

    /// Links to the entry's torrent and its History (UI-001 slice 9, TUI-016, TUI-034; wording agreed 2026-12-07).
    private func logRelatedData(_ log: TorrentCoreActivityLogEntry) -> some View {
        let note = log.torrentID == nil ? "This log entry is not about a torrent." : ""
        return TorrentCoreMacRelatedData {
            Button("Torrent", systemImage: "arrow.down.circle") {
                if let torrentID = log.torrentID {
                    showTorrent(torrentID)
                }
            }
            .disabled(log.torrentID == nil)
            .torrentCoreHelp(note)
            .accessibilityIdentifier("logs.showTorrent")
            Button("History", systemImage: "clock") {
                if let torrentID = log.torrentID {
                    showHistory(torrentID)
                }
            }
            .disabled(log.torrentID == nil)
            .torrentCoreHelp(note)
            .accessibilityIdentifier("logs.showHistory")
        }
    }

    private var logInspector: some View {
        ScrollView {
            if let log = selectedLog {
                VStack(alignment: .leading, spacing: 12) {
                    TorrentCoreMacOverlayTitle(
                        title: "Log Entry",
                        subtitle: TorrentCoreMacOverlayTitle.subtitle(
                            log.level ?? "",
                            log.category.map { TorrentCoreDisplayFormatter.codeWords($0) } ?? ""
                        ),
                        help: TorrentCoreHelpCatalog.Logs.selectedEntry
                    )
                    .padding(.trailing, 36)
                    logRelatedData(log)
                    TorrentCoreMacOverlayGroup(title: "Entry") {
                        TorrentCoreMacOverlayFields {
                            TorrentCoreMacOverlayLongField("Message", log.message ?? "No message")
                            TorrentCoreMacOverlayField(
                                "Occurred",
                                TorrentCoreDisplayFormatter.timestamp(log.occurredAt)
                            )
                            TorrentCoreMacOverlayField("Level", log.level ?? TorrentCoreDisplayFormatter.missing)
                            TorrentCoreMacOverlayField(
                                "Category",
                                TorrentCoreDisplayFormatter.codeWords(log.category)
                            )
                            TorrentCoreMacOverlayField(
                                "Event Type",
                                log.eventType ?? TorrentCoreDisplayFormatter.missing
                            )
                        }
                    }
                    TorrentCoreMacOverlayGroup(title: "Identifiers") {
                        TorrentCoreMacOverlayFields {
                            TorrentCoreMacOverlayCopyableField(
                                "Torrent ID",
                                log.torrentID?.uuidString,
                                accessibilityIdentifier: "logs.copyTorrentID"
                            )
                            TorrentCoreMacOverlayCopyableField(
                                "Service Instance ID",
                                log.serviceInstanceID?.uuidString,
                                accessibilityIdentifier: "logs.copyServiceInstanceID"
                            )
                            TorrentCoreMacOverlayCopyableField(
                                "Trace ID",
                                log.traceID,
                                accessibilityIdentifier: "logs.copyTraceID"
                            )
                        }
                    }
                    if let details = log.detailsJSON, !details.isEmpty {
                        TorrentCoreMacOverlayGroup(title: "Details") {
                            // Valid JSON shows indented, one key per line, as the Service wrote it (UI-001 slice 9,
                            // TUI-033); other text shows as it is.
                            Text(TorrentCoreDisplayFormatter.indentedJSON(details) ?? details)
                                .torrentCoreFont(.body, monospaced: true)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("logs.details")
                        }
                    }
                }
                .padding(16)
            }
        }
        .accessibilityIdentifier("logs.inspector.content")
        .overlay(alignment: .topTrailing) {
            Button("Close", systemImage: "xmark") {
                isInspectorPresented = false
            }
            .labelStyle(.iconOnly)
            .padding(12)
            .accessibilityIdentifier("logs.inspector.close")
        }
    }

    private var selectedLog: TorrentCoreActivityLogEntry? {
        session.logs.value?.first(where: { $0.logEntryID == selectedLogID })
    }

    private var filteredLogs: [TorrentCoreActivityLogEntry] {
        let searchText = filters.trimmedSearchText
        guard !searchText.isEmpty else {
            return session.logs.value ?? []
        }
        return (session.logs.value ?? []).filter { log in
            [
                log.level,
                log.category,
                log.eventType,
                log.message,
                log.detailsJSON,
                log.traceID,
                log.torrentID?.uuidString,
                log.serviceInstanceID?.uuidString,
            ]
            .compactMap { $0 }
            .contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
    }

    /// Any applied filter or search makes an empty result "No Matching Log Entries" (UI-001 slice 5, B-06).
    private var hasAppliedFiltersOrSearch: Bool {
        filters != TorrentCoreMacLogFilters()
    }

    private var query: TorrentCoreLogQuery { filters.query }

    private var sortedLogItems: [TorrentCoreMacLogTableItem] {
        filteredLogs
            .map { TorrentCoreMacLogTableItem(log: $0) }
            .sorted(using: comparatorOrder)
    }

    private var currentPage: [TorrentCoreMacLogTableItem] {
        TorrentCoreMacTableSupport.page(
            sortedLogItems,
            index: pageIndex,
            size: pageSize
        )
    }

    private var comparatorOrder: [KeyPathComparator<TorrentCoreMacLogTableItem>] {
        sortDescriptors.map { $0.field.comparator(descending: $0.descending) }
    }

    private var tableSortOrder: Binding<[KeyPathComparator<TorrentCoreMacLogTableItem>]> {
        Binding(
            get: { comparatorOrder },
            set: { proposed in
                guard let comparator = proposed.first,
                      let field = TorrentCoreMacLogSortField.field(for: comparator.keyPath)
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

    private func clampPageAndReconcileSelection() {
        pageIndex = TorrentCoreMacTableSupport.clampedPageIndex(
            pageIndex,
            count: sortedLogItems.count,
            size: pageSize
        )
        reconcileSelectionWithCurrentPage()
    }

    private func reconcileSelectionWithCurrentPage() {
        guard let selectedLogID else { return }
        guard currentPage.contains(where: { $0.logEntryID == selectedLogID }) else {
            self.selectedLogID = nil
            isInspectorPresented = false
            return
        }
    }

    private var logCategoryOptions: [String] {
        uniqueLogOptions(
            (session.activityLogFilterOptions.value?.categories ?? [])
                + (session.logs.value ?? []).compactMap(\.category),
            preserving: draft.category
        )
    }

    private var logEventTypeOptions: [String] {
        uniqueLogOptions(
            (session.activityLogFilterOptions.value?.eventTypes ?? [])
                + (session.logs.value ?? []).compactMap(\.eventType),
            preserving: draft.eventType
        )
    }

    private func uniqueLogOptions(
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
        if case .loading = session.logs.phase {
            return "Requesting recent activity logs from TorrentCore."
        }
        return switch session.connectionState {
        case .noProfile:
            "Create or select a connection before loading logs."
        case let .offline(_, _, message):
            message
        case .connecting:
            "Checking TorrentCore.Service…"
        case .notConnected:
            "Refresh to connect to the selected TorrentCore installation."
        case .connected:
            "TorrentCore did not return log entries."
        }
    }

    private var unavailableTitle: String {
        if case .loading = session.logs.phase {
            return "Loading Logs"
        }
        return "Logs Unavailable"
    }

    private var unavailableSystemImage: String {
        if case .loading = session.logs.phase {
            return "arrow.trianglehead.2.clockwise"
        }
        return "doc.text.magnifyingglass"
    }

    private func applyFilters() {
        filters = draft
        selectedLogID = nil
        isInspectorPresented = false
        pageIndex = 0
        contextChanged()
    }

    private func clearFilters() {
        draft = TorrentCoreMacLogFilters()
        applyFilters()
    }

    private func resetFilters() {
        draft = .defaultFilters()
        applyFilters()
    }

    private func deleteOrphanedLogs() {
        Task {
            do {
                let result = try await session.deleteOrphanedLogs()
                actionMessage = "Deleted \(result.deletedLogEntryCount.formatted()) orphaned log entries."
            } catch {
                actionError = TorrentCoreMacErrorPresenter.message(error)
            }
        }
    }

    static let defaultSortDescriptors = [
        TorrentCoreMacSortDescriptor(
            field: TorrentCoreMacLogSortField.occurredAt,
            descending: true
        ),
    ]

    static let exportHeaders = [
        "Category",
        "Details JSON",
        "Event Type",
        "Level",
        "Log Entry ID",
        "Message",
        "Occurred At",
        "Service Instance ID",
        "Torrent ID",
        "Trace ID",
    ]

    static func exportRow(_ value: TorrentCoreActivityLogEntry) -> [String] {
        [
            value.category ?? "",
            value.detailsJSON ?? "",
            value.eventType ?? "",
            value.level ?? "",
            String(value.logEntryID),
            value.message ?? "",
            TorrentCoreMacTableExport.localTimestamp(value.occurredAt),
            value.serviceInstanceID?.uuidString ?? "",
            value.torrentID?.uuidString ?? "",
            value.traceID ?? "",
        ]
    }

    private func color(for level: String?) -> Color {
        switch level?.lowercased() {
        case "warning": TorrentCoreMacTheme.warning
        case "error", "critical": TorrentCoreMacTheme.error
        case "debug", "trace": .secondary
        default: .primary
        }
    }
}
