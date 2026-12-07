import Foundation
import Testing
import TorrentCoreAPI
@testable import TorrentCore

@Test
func macNavigationDestinationsExposeStableAccessibleMetadata() {
    #expect(TorrentCoreMacDestination.allCases.map(\.rawValue) == [
        "dashboard",
        "torrents",
        "history",
        "logs",
        "serviceSettings",
        "connection",
        "settings",
    ])
    #expect(TorrentCoreMacDestination.connection.title == "Connection")
    #expect(TorrentCoreMacDestination.settings.title == "Settings")
    #expect(TorrentCoreMacDestination.allCases.filter(\.hasDraft) == [.serviceSettings, .settings])
    #expect(TorrentCoreMacDestination.dashboard.systemImage.isEmpty == false)
    #expect(TorrentCoreMacDestination.torrents.systemImage.isEmpty == false)
    #expect(TorrentCoreMacDestination.history.title == "History")
    #expect(TorrentCoreMacDestination.logs.systemImage.isEmpty == false)
    #expect(TorrentCoreMacDestination.serviceSettings.title == "Service Settings")
}

@Test
func serviceSettingsExposeCleanupAfterCategories() {
    let groups = TorrentCoreMacServiceSettingsView.SettingsGroup.allCases
    #expect(groups.contains(where: { $0.title == "VPN Egress" }))
    #expect(groups.suffix(2).map(\.title) == ["Categories", "Cleanup"])
    #expect(groups.last?.systemImage.isEmpty == false)
}

@Test
func cleanupDatesUseSevenAndThirtyDayDefaultsAndRejectFutureDates() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let now = try #require(
        DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: 2026,
            month: 7,
            day: 28,
            hour: 17
        ).date
    )
    let defaults = TorrentCoreMacCleanupDates.defaults(now: now, calendar: calendar)
    let expectedLogs = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now))
    let expectedHistory = calendar.date(byAdding: .day, value: -30, to: calendar.startOfDay(for: now))
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)

    #expect(defaults.logs == expectedLogs)
    #expect(defaults.history == expectedHistory)
    #expect(TorrentCoreMacCleanupDates.isFuture(now, now: now, calendar: calendar) == false)
    #expect(
        TorrentCoreMacCleanupDates.isFuture(
            try #require(tomorrow),
            now: now,
            calendar: calendar
        )
    )
}

@Test
func macAppearancePreferenceExposesTheAgreedDeviceLocalChoices() {
    #expect(TorrentCoreMacAppearance.allCases.map(\.rawValue) == [
        "system",
        "light",
        "dark",
    ])
    #expect(TorrentCoreMacAppearance.system.title == "System")
    #expect(TorrentCoreMacAppearance.light.title == "Light")
    #expect(TorrentCoreMacAppearance.dark.title == "Dark")
    #expect(TorrentCoreMacAppearance.system.colorScheme == nil)
    #expect(TorrentCoreMacAppearance.light.colorScheme == .light)
    #expect(TorrentCoreMacAppearance.dark.colorScheme == .dark)
}

@Test
func addMagnetValidationRejectsOnlyClearlyInvalidInput() {
    #expect(TorrentCoreMacMagnetValidation.isValid(
        "magnet:?xt=urn:btih:a20db864aa3a28fa79f6f0815ba13c64132aa55c&dn=Disposable"
    ))
    #expect(TorrentCoreMacMagnetValidation.isValid(
        "  MAGNET:?XT=urn:btmh:1220abcdef  "
    ))
    #expect(!TorrentCoreMacMagnetValidation.isValid(""))
    #expect(!TorrentCoreMacMagnetValidation.isValid("not-a-magnet"))
    #expect(!TorrentCoreMacMagnetValidation.isValid("magnet:?dn=Missing%20Exact%20Topic"))
    #expect(!TorrentCoreMacMagnetValidation.isValid("magnet:?xt="))
}

@Test
func tablePagingClampsBoundariesAndReportsTheDisplayedRange() {
    let values = Array(1...61)

    #expect(TorrentCoreMacTableSupport.page(values, index: -1, size: 25) == Array(1...25))
    #expect(TorrentCoreMacTableSupport.page(values, index: 2, size: 25) == Array(51...61))
    #expect(TorrentCoreMacTableSupport.page(values, index: 99, size: 25) == Array(51...61))
    #expect(TorrentCoreMacTableSupport.maximumPageIndex(count: 61, size: 25) == 2)
    #expect(TorrentCoreMacTableSupport.clampedPageIndex(99, count: 61, size: 25) == 2)
    #expect(TorrentCoreMacTableSupport.resultRangeLabel(count: 61, pageIndex: 2, pageSize: 25) == "51–61 of 61")
    #expect(TorrentCoreMacTableSupport.resultRangeLabel(count: 0, pageIndex: 4, pageSize: 25) == "0 results")
    #expect(TorrentCoreMacTableSupport.pageSizes == [25, 50, 100, 250, 1_000, 5_000])
    #expect(TorrentCoreMacTableSupport.defaultPageSize == 25)
}

@Test
@MainActor
func orderedTableSortStorageRoundTripsWithoutLosingPriority() throws {
    enum Field: String, Codable, Hashable {
        case name
        case state
        case added
    }
    let expected = [
        TorrentCoreMacSortDescriptor(field: Field.state, descending: true),
        TorrentCoreMacSortDescriptor(field: Field.added, descending: false),
        TorrentCoreMacSortDescriptor(field: Field.name, descending: false),
    ]

    let stored = TorrentCoreMacSortStorage.encode(expected)
    let decoded = try #require(TorrentCoreMacSortStorage.decode(stored, as: Field.self))

    #expect(decoded == expected)
    #expect(TorrentCoreMacSortStorage.decode("not-base64", as: Field.self) == nil)
    #expect(TorrentCoreMacTorrentsView.defaultSortDescriptors == [
        TorrentCoreMacSortDescriptor(field: TorrentCoreMacTorrentSortField.state, descending: false),
        TorrentCoreMacSortDescriptor(field: TorrentCoreMacTorrentSortField.progress, descending: true),
    ])
}

@Test
func tableExportEscapesQuotedDelimiterRowsAndUsesLocalTimestamps() throws {
    let content = TorrentCoreMacTableExport.delimitedContent(
        headers: ["Name", "Detail"],
        rows: [["Example ## Torrent", "line one\n\"line two\""]]
    )
    var components = DateComponents()
    components.calendar = Calendar.current
    components.year = 2026
    components.month = 12
    components.day = 5
    components.hour = 15
    components.minute = 4
    components.second = 9
    let date = try #require(components.date)

    #expect(content == "Name##Detail\n\"Example ## Torrent\"##\"line one \"\"line two\"\"\"\n")
    #expect(TorrentCoreMacTableExport.localTimestamp(date) == "2026-12-05 15:04:09")
    #expect(TorrentCoreMacTableExport.localTimestamp(nil).isEmpty)
    #expect(TorrentCoreMacTableExport.sanitizedFileName(" Torrents / selected: now.csv ") == "Torrents-selected-now.csv")
    #expect(TorrentCoreMacTableExport.sanitizedFileName("a - - b---c.csv") == "a-b-c.csv")
}

@Test
@MainActor
func torrentExportKeepsFullSummaryFieldOrder() {
    var summary = TorrentCorePreviewFixtures.downloadingTorrent
    summary.priorityQueuePosition = 4
    summary.heldQueuePosition = 7
    summary.isQueueHeld = true
    summary.completionCallbackState = "Pending"
    let row = TorrentCoreMacTorrentsView.exportRow(summary)

    #expect(row.count == TorrentCoreMacTorrentsView.exportHeaders.count)
    #expect(TorrentCoreMacTorrentsView.exportHeaders.first == "Torrent ID")
    #expect(row.first == summary.torrentID?.uuidString)
    #expect(TorrentCoreMacTorrentsView.exportHeaders[17] == "Priority Queue Position")
    #expect(row[17] == "4")
    #expect(TorrentCoreMacTorrentsView.exportHeaders[19] == "Is Queue Held")
    #expect(row[19] == "Yes")
    #expect(TorrentCoreMacTorrentsView.exportHeaders[23] == "Completion Callback State")
    #expect(row[23] == "Pending")
    #expect(TorrentCoreMacTorrentsView.exportHeaders.last == "Can Resume On Hold")
}

@Test
func tableExportScopeUsesTheSelectedRowOrEveryFilteredResult() {
    let all = ["first", "second"]

    #expect(TorrentCoreMacExportScope.selected.rows(selected: "second", all: all) == ["second"])
    #expect(TorrentCoreMacExportScope.selected.rows(selected: nil as String?, all: all).isEmpty)
    #expect(TorrentCoreMacExportScope.all.rows(selected: "second", all: all) == all)
}

@Test
func trailingOverlayWidthUsesTheAcceptedBounds() {
    #expect(TorrentCoreMacTableSupport.clampedOverlayWidth(120) == 340)
    #expect(TorrentCoreMacTableSupport.clampedOverlayWidth(480) == 480)
    #expect(TorrentCoreMacTableSupport.clampedOverlayWidth(900) == 720)
}

@Test
@MainActor
func historyAndLogsRestoreTheirExistingDefaultSorts() {
    #expect(TorrentCoreMacHistoryView.defaultSortDescriptors == [
        TorrentCoreMacSortDescriptor(
            field: TorrentCoreMacHistorySortField.lastUpdated,
            descending: true
        ),
    ])
    #expect(TorrentCoreMacLogsView.defaultSortDescriptors == [
        TorrentCoreMacSortDescriptor(
            field: TorrentCoreMacLogSortField.occurredAt,
            descending: true
        ),
    ])
}

@Test
@MainActor
func historyExportKeepsEverySummaryFieldInStableOrder() throws {
    let summary = try #require(TorrentCorePreviewFixtures.history.dropFirst().first)
    let row = TorrentCoreMacHistoryView.exportRow(summary)

    #expect(row.count == TorrentCoreMacHistoryView.exportHeaders.count)
    #expect(TorrentCoreMacHistoryView.exportHeaders.first == "Category Key")
    #expect(row.first == summary.categoryKey)
    #expect(TorrentCoreMacHistoryView.exportHeaders[1] == "Completion Callback Final Result")
    #expect(row[1] == summary.completionCallbackFinalResult)
    #expect(TorrentCoreMacHistoryView.exportHeaders[8] == "Last Updated At")
    #expect(row[8] == TorrentCoreMacTableExport.localTimestamp(summary.lastUpdatedAt))
    #expect(TorrentCoreMacHistoryView.exportHeaders[22] == "Name")
    #expect(row[22] == summary.name)
    #expect(TorrentCoreMacHistoryView.exportHeaders[30] == "Torrent ID")
    #expect(row[30] == summary.torrentID?.uuidString)
    #expect(TorrentCoreMacHistoryView.exportHeaders[31] == "Rejection Reason")
    #expect(row[31] == (summary.payloadRejection?.reason ?? ""))
    #expect(TorrentCoreMacHistoryView.exportHeaders.last == "Rejection Next Attempt")
    #expect(row.last == "")
}

@Test
@MainActor
func logExportKeepsEveryEntryFieldInStableOrder() throws {
    let log = try #require(TorrentCorePreviewFixtures.activityLogs.first)
    let row = TorrentCoreMacLogsView.exportRow(log)

    #expect(row.count == TorrentCoreMacLogsView.exportHeaders.count)
    #expect(TorrentCoreMacLogsView.exportHeaders.first == "Category")
    #expect(row.first == log.category)
    #expect(TorrentCoreMacLogsView.exportHeaders[1] == "Details JSON")
    #expect(row[1] == log.detailsJSON)
    #expect(TorrentCoreMacLogsView.exportHeaders[4] == "Log Entry ID")
    #expect(row[4] == String(log.logEntryID))
    #expect(TorrentCoreMacLogsView.exportHeaders[6] == "Occurred At")
    #expect(row[6] == TorrentCoreMacTableExport.localTimestamp(log.occurredAt))
    #expect(TorrentCoreMacLogsView.exportHeaders.last == "Trace ID")
    #expect(row.last == log.traceID)
}

@Test
@MainActor
func peerAndTrackerTablesRestoreTheirAgreedDefaultSorts() {
    #expect(TorrentCoreMacPeersSheet.defaultSortDescriptors == [
        TorrentCoreMacSortDescriptor(
            field: TorrentCoreMacPeerSortField.endpoint,
            descending: false
        ),
    ])
    #expect(TorrentCoreMacTrackersSheet.defaultSortDescriptors == [
        TorrentCoreMacSortDescriptor(
            field: TorrentCoreMacTrackerSortField.tier,
            descending: false
        ),
        TorrentCoreMacSortDescriptor(
            field: TorrentCoreMacTrackerSortField.number,
            descending: false
        ),
    ])
}

@Test
@MainActor
func peerExportKeepsEveryReceivedFieldInStableOrder() throws {
    let peer = try #require(TorrentCorePreviewFixtures.peers.first)
    let row = TorrentCoreMacPeersSheet.exportRow(peer)

    #expect(row.count == TorrentCoreMacPeersSheet.exportHeaders.count)
    #expect(TorrentCoreMacPeersSheet.exportHeaders.first == "Client")
    #expect(row.first == peer.client)
    #expect(TorrentCoreMacPeersSheet.exportHeaders[5] == "Endpoint")
    #expect(row[5] == peer.endpoint)
    #expect(TorrentCoreMacPeersSheet.exportHeaders.last == "Uploaded Bytes")
    #expect(row.last == String(peer.uploadedBytes))
}

@Test
@MainActor
func trackerExportKeepsEveryReceivedFieldInStableOrder() throws {
    let tracker = try #require(TorrentCorePreviewFixtures.trackers.last)
    let row = TorrentCoreMacTrackersSheet.exportRow(tracker)

    #expect(row.count == TorrentCoreMacTrackersSheet.exportHeaders.count)
    #expect(TorrentCoreMacTrackersSheet.exportHeaders.first == "Address")
    #expect(row.first == tracker.address)
    #expect(TorrentCoreMacTrackersSheet.exportHeaders[1] == "Can Announce")
    #expect(row[1] == "Yes")
    #expect(TorrentCoreMacTrackersSheet.exportHeaders[8] == "Tier Number")
    #expect(row[8] == String(tracker.tierNumber))
    #expect(TorrentCoreMacTrackersSheet.exportHeaders.last == "Warning Message")
    #expect(row.last == tracker.warningMessage)
}

@Test
func nativeViewsUseThemeRolesInsteadOfLiteralColours() throws {
    // UI-001 slice 2: one colour definition (TorrentCoreMacTheme); views use its roles, never a literal colour.
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: appFolder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    #expect(files.count > 10)
    let literal = try NSRegularExpression(
        pattern: #"\.(orange|red|green|blue|yellow|purple|pink|teal|mint|cyan|indigo|brown|gray|grey)\b|\bColor\(|\bNSColor\(|accentColor"#
    )
    var violations: [String] = []
    for file in files {
        var text = try String(contentsOf: file, encoding: .utf8)
        if let start = text.range(of: "enum TorrentCoreMacTheme {"),
           let end = text.range(of: "\n}\n", range: start.upperBound..<text.endIndex)
        {
            text.removeSubrange(start.lowerBound..<end.upperBound)
        }
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            let range = NSRange(line.startIndex..., in: line)
            if literal.firstMatch(in: line, range: range) != nil {
                violations.append("\(file.lastPathComponent) line \(index + 1): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }
    #expect(violations.isEmpty, "Use TorrentCoreMacTheme roles: \(violations.joined(separator: "; "))")
}

@Test
func nativeViewsUseSharedTextStylesInsteadOfFixedFonts() throws {
    // UI-001 slice 3: every font is made in TorrentCoreMacText; views use torrentCoreFont, never a fixed font or size,
    // so all text follows the Text Size setting.
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: appFolder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    #expect(files.count > 10)
    let fixed = try NSRegularExpression(
        pattern: #"(?<!TorrentCoreMacText)\.font\((?!TorrentCoreMacText\.)|\.system\(size:|\bNSFont\b|\bFont\.(system|custom)\(|\.custom\("#
    )
    var violations: [String] = []
    for file in files {
        var text = try String(contentsOf: file, encoding: .utf8)
        if let start = text.range(of: "enum TorrentCoreMacText {"),
           let end = text.range(of: "\n}\n", range: start.upperBound..<text.endIndex)
        {
            text.removeSubrange(start.lowerBound..<end.upperBound)
        }
        for line in text.components(separatedBy: "\n") {
            let range = NSRange(line.startIndex..., in: line)
            if fixed.firstMatch(in: line, range: range) != nil {
                violations.append("\(file.lastPathComponent): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }
    #expect(violations.isEmpty, "Use torrentCoreFont: \(violations.joined(separator: "; "))")
}

@Test
func nativeViewsUseSharedValueFormattersInsteadOfOwnPlaceholdersAndUnits() throws {
    // UI-001 slice 4: missing values, sizes, rates, and export dates come from TorrentCoreDisplayFormatter, so every
    // view shows `—`, KB units, and local `yyyy-MM-dd HH:mm:ss` the same way.
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: appFolder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    #expect(files.count > 10)
    let ownFormatting = try NSRegularExpression(
        pattern: #""--"|"N/A"|\bByteCountFormatter\b|\.byteCount\(|\bISO8601DateFormatter\b|amPM:"#
    )
    var violations: [String] = []
    for file in files {
        let text = try String(contentsOf: file, encoding: .utf8)
        for line in text.components(separatedBy: "\n") {
            let range = NSRange(line.startIndex..., in: line)
            if ownFormatting.firstMatch(in: line, range: range) != nil {
                violations.append("\(file.lastPathComponent): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }
    #expect(
        violations.isEmpty,
        "Use TorrentCoreDisplayFormatter: \(violations.joined(separator: "; "))"
    )
}

@Test
func refreshLivesInTheMainToolbarAndColumnsKeepTheSharedMinimum() throws {
    // UI-001 slice 5: Refresh is the main toolbar's only (sheets use the button-less ⌘R shortcut); the main toolbar is
    // plain, as TVMaze's, so AppKit keeps no saved layout for it; every column's minimum is the shared 16 pt.
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: appFolder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    #expect(files.count > 10)
    let ownRefresh = try NSRegularExpression(pattern: #"Label\("Refresh"|Button\("Refresh"\)"#)
    let customisableToolbar = try NSRegularExpression(pattern: #"\.toolbar\(id:|\.customizationBehavior\("#)
    let ownMinimum = try NSRegularExpression(pattern: #"\.width\(min: [0-9]"#)
    var violations: [String] = []
    for file in files {
        let text = try String(contentsOf: file, encoding: .utf8)
        for line in text.components(separatedBy: "\n") {
            let range = NSRange(line.startIndex..., in: line)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if ownRefresh.firstMatch(in: line, range: range) != nil,
               file.lastPathComponent != "TorrentCoreMacContentView.swift" {
                violations.append("\(file.lastPathComponent): own Refresh: \(trimmed)")
            }
            if customisableToolbar.firstMatch(in: line, range: range) != nil {
                violations.append("\(file.lastPathComponent): customisable toolbar: \(trimmed)")
            }
            if ownMinimum.firstMatch(in: line, range: range) != nil {
                violations.append("\(file.lastPathComponent): column minimum: \(trimmed)")
            }
        }
    }
    #expect(TorrentCoreMacTableColumnSizing.minimumWidth == 16)
    #expect(violations.isEmpty, "\(violations.joined(separator: "; "))")
}

@Test
func filterBarsShareTheButtonsAndDateTimeFiltersAndLoadWithNoRowLimit() throws {
    // UI-001 slice 6: every table uses the shared Search · Clear Filters · Reset Filters (B-09), nothing filters as you
    // type, History and Logs use the shared date-time filter (B-13), and no list asks for a row limit (TUI-030).
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: appFolder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    #expect(files.count > 10)
    let ownFilterButton = try NSRegularExpression(pattern: #"Button\("(Search|Clear Filters|Reset Filters)""#)
    let asYouType = try NSRegularExpression(pattern: #"\.onChange\(of: (searchText|draft|stored\w*Filter)\b"#)
    let systemDatePicker = try NSRegularExpression(pattern: #"DatePicker\("#)
    let rowLimit = try NSRegularExpression(pattern: #"take: [0-9]"#)
    var violations: [String] = []
    var sharedButtonUsers: Set<String> = []
    for file in files {
        let name = file.lastPathComponent
        let text = try String(contentsOf: file, encoding: .utf8)
        if text.contains("TorrentCoreMacFilterButtons(") { sharedButtonUsers.insert(name) }
        guard name != "TorrentCoreMacTableSupport.swift" else { continue }
        for line in text.components(separatedBy: "\n") {
            let range = NSRange(line.startIndex..., in: line)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if ownFilterButton.firstMatch(in: line, range: range) != nil {
                violations.append("\(name): own filter button: \(trimmed)")
            }
            if asYouType.firstMatch(in: line, range: range) != nil {
                violations.append("\(name): filters as you type: \(trimmed)")
            }
            // Service Settings' cleanup dates are not table filters (slice 10).
            if systemDatePicker.firstMatch(in: line, range: range) != nil,
               ["TorrentCoreMacHistoryView.swift", "TorrentCoreMacLogsView.swift"].contains(name) {
                violations.append("\(name): own date picker: \(trimmed)")
            }
            if rowLimit.firstMatch(in: line, range: range) != nil {
                violations.append("\(name): row limit: \(trimmed)")
            }
        }
    }
    #expect(sharedButtonUsers == [
        "TorrentCoreMacDashboardView.swift",
        "TorrentCoreMacHistoryView.swift",
        "TorrentCoreMacLogsView.swift",
        "TorrentCoreMacTorrentsView.swift",
    ])
    #expect(violations.isEmpty, "\(violations.joined(separator: "; "))")
    #expect(TorrentCoreMacLogFilters().query.take == TorrentCoreLogQuery.allRows)
    #expect(TorrentCoreMacHistoryFilters().query.take == nil)
}

@Test
func dateTimeBoundsIncludeTheWholeStatedSecondOrDay() throws {
    // UI-001 slice 6 (B-13), as TVMaze's timestampBound: From starts at the stated second (or 00:00:00); To runs to the
    // end of the stated second (or 23:59:59.999).
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    let dayStart = Date(timeIntervalSince1970: 1_796_515_200) // 2026-12-06 00:00:00 UTC
    let whole = TorrentCoreMacDateTimeRange(fromDate: "2026-12-06", toDate: "2026-12-06")
    #expect(whole.fromBound(calendar: calendar) == dayStart)
    #expect(whole.toBound(calendar: calendar) == dayStart.addingTimeInterval(86_399.999))
    let timed = TorrentCoreMacDateTimeRange(
        fromDate: "2026-12-06", fromTime: "08:15:30", toDate: "2026-12-06", toTime: "09:00:00"
    )
    #expect(timed.fromBound(calendar: calendar) == dayStart.addingTimeInterval(29_730))
    #expect(timed.toBound(calendar: calendar) == dayStart.addingTimeInterval(32_400.999))
    #expect(TorrentCoreMacDateTimeRange().fromBound(calendar: calendar) == nil)
    #expect(TorrentCoreMacDateTimeRange().isAny)
    #expect(TorrentCoreMacDateTimeStorage.timeComponents(fromValue: "24:00:00") == nil)
}

@Test
func tableFiltersSaveAndRestoreAndTorrentsKeepEarlierSavedChoices() throws {
    // UI-001 slice 6 (B-08): filters are saved as entered under each view's Filters.v1 key, dates included (as TVMaze);
    // Torrents picks up the State, Category, and Reason that builds before 1.6.0 saved separately.
    let suite = "TorrentCoreMacTests.Filters.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    #expect(TorrentCoreMacHistoryFilters.saved(defaults: defaults).range == .today())
    var history = TorrentCoreMacHistoryFilters(outcome: "Abandoned")
    history.range = TorrentCoreMacDateTimeRange(fromDate: "2026-12-01", fromTime: "06:00:00", toDate: "2026-12-02")
    history.save(defaults: defaults)
    #expect(TorrentCoreMacHistoryFilters.saved(defaults: defaults) == history)

    defaults.set("Downloading", forKey: "TorrentCore.Mac.Torrents.StateFilter.v1")
    defaults.set("TV", forKey: "TorrentCore.Mac.Torrents.CategoryFilter.v1")
    #expect(TorrentCoreMacTorrentFilters.saved(defaults: defaults) == .init(state: "Downloading", category: "TV"))
    TorrentCoreMacTorrentFilters(searchText: "alpha").save(defaults: defaults)
    #expect(TorrentCoreMacTorrentFilters.saved(defaults: defaults) == .init(searchText: "alpha"))

    // Native 1.12.1: the Slow Operations graph keeps its operation and range; Reset is today from 00:00:00, no end.
    let today = TorrentCoreMacDateTimeStorage.dateValue(Date())
    #expect(TorrentCoreMacSlowOperationFilters.saved(defaults: defaults).range == .init(fromDate: today))
    #expect(TorrentCoreMacSlowOperationFilters.saved(defaults: defaults).operation == nil)
    let slow = TorrentCoreMacSlowOperationFilters(
        operation: "manager_tracker_announce",
        range: .init(fromDate: "2026-12-06", toDate: "2026-12-07", toTime: "09:00:00")
    )
    slow.save(defaults: defaults)
    #expect(TorrentCoreMacSlowOperationFilters.saved(defaults: defaults) == slow)
}

@Test
func nativeViewsTakeListsAndOperatorWordingFromTheService() throws {
    // UI-001 slice 8 (A-01, A-03): the allowed values, callback labels, and VPN sentences come from the Service;
    // views keep no copies of their own.
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(at: appFolder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    #expect(files.count > 10)
    let copies = [
        // Settings choices
        "Stop after ratio", "After completion delay", "Plain text preferred", "Encrypted preferred",
        "Encrypted required", "Direct ISP only", "Any validation failure",
        // Log levels and History outcomes as fixed picker rows
        ".some(.debug)", ".some(.critical)", "Text(\"Abandoned\")", "TorrentCoreKnownTorrentState",
        // Completion callback labels
        "Waiting For Final Payload", "Waiting For TVMaze", "Final Feedback Received", "Callback Failed",
        "Callback Timed Out",
        // VPN sentences
        "direct ISP connection", "The VPN check", "could not restart", "could not be paused cleanly",
        "Torrent processing is active", "Torrent processing is paused", "unavailable from this Service version",
    ]
    var violations: [String] = []
    for file in files {
        let text = try String(contentsOf: file, encoding: .utf8)
        for copy in copies where text.contains(copy) {
            violations.append("\(file.lastPathComponent): \(copy)")
        }
    }
    #expect(violations.isEmpty, "Use the Service lists and wording: \(violations.joined(separator: "; "))")
}

@Test
func overlaysUseThePopoverHoverNote() throws {
    // UI-001 slice 9 (B-18): macOS shows no `.help` tooltip over the table beneath an overlay, so the Torrents,
    // History, and Logs overlays use `torrentCoreHelp`; `.help` stays outside overlays.
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let overlays: [(file: String, start: String, end: String)] = [
        ("TorrentCoreMacTorrentsView.swift", "private struct TorrentCoreMacTorrentInspector: View {",
         "enum TorrentCoreMacMagnetValidation {"),
        ("TorrentCoreMacHistoryView.swift", "private var historyInspector: some View {",
         "private func copyMagnet(_ magnetURI: String?) {"),
        ("TorrentCoreMacLogsView.swift", "private func logRelatedData(", "private var selectedLog:"),
        ("TorrentCoreMacComponents.swift", "// MARK: - Overlay pieces", "struct TorrentCoreMacCopyButton: View {"),
        ("TorrentCoreMacComponents.swift", "private struct TorrentCoreMacTrailingOverlayModifier",
         "private struct TorrentCoreMacFixedTrailingOverlayModifier"),
    ]
    var violations: [String] = []
    for overlay in overlays {
        let text = try String(contentsOf: appFolder.appendingPathComponent(overlay.file), encoding: .utf8)
        let start = try #require(text.range(of: overlay.start), "\(overlay.file): \(overlay.start)")
        let end = try #require(
            text.range(of: overlay.end, range: start.upperBound..<text.endIndex),
            "\(overlay.file): \(overlay.end)"
        )
        if text[start.lowerBound..<end.lowerBound].contains(".help(") {
            violations.append(overlay.file)
        }
    }
    #expect(violations.isEmpty, "Use torrentCoreHelp inside overlays: \(violations.joined(separator: ", "))")
}

@Test
func messagesShareOneLowerLeftBoxAndSettingsIsAMainWindowView() throws {
    // UI-001 slice 10 (B-25, TUI-043, TUI-002, B-03): one message box in the lower left of the window instead of
    // action-failure dialogs, Settings in the main window instead of its own window, and checkboxes for yes/no
    // settings.
    let appFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac", isDirectory: true)
    let files = try FileManager.default.contentsOfDirectory(atPath: appFolder.path)
        .filter { $0.hasSuffix(".swift") }
        .sorted()
    var sources: [String: String] = [:]
    for file in files {
        sources[file] = try String(contentsOf: appFolder.appendingPathComponent(file), encoding: .utf8)
    }

    let failureDialogs = sources.filter { $0.value.contains("Action Failed") }.keys.sorted()
    #expect(failureDialogs.isEmpty, "Action failures go to the message box: \(failureDialogs)")

    let switches = sources.filter { $0.value.contains(".toggleStyle(.switch)") }.keys.sorted()
    #expect(switches.isEmpty, "Yes/no settings are checkboxes: \(switches)")

    let app = try #require(sources["TorrentCoreMacApp.swift"])
    #expect(!app.contains("Settings {"), "Settings is a main-window destination, not a Settings scene")

    let support = try #require(sources["TorrentCoreMacTableSupport.swift"])
    #expect(support.contains(".overlay(alignment: .bottomLeading)"), "The message box sits in the lower left")

    let ownToasts = sources
        .filter { $0.key != "TorrentCoreMacContentView.swift" && $0.key != "TorrentCoreMacTorrentDiagnosticsView.swift" }
        .filter { $0.value.contains(".torrentCoreToast(") }
        .keys
        .sorted()
    #expect(ownToasts.isEmpty, "Views use the window message box: \(ownToasts)")
}

@Test
func dashboardHasNoEventFeedAndUsesBaselineCardHeaders() throws {
    // UI-001 slice 11 (TUI-008, TUI-009): the lifecycle feed left the Dashboard, and card headers are one line, orange,
    // uppercase, one text size up.
    let file = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Apps/TorrentCoreMac/TorrentCoreMacDashboardView.swift")
    let text = try String(contentsOf: file, encoding: .utf8)
    #expect(!text.contains("dashboardLifecycle"), "The Dashboard has no lifecycle event feed")
    #expect(!text.contains("recentEvents"), "The Dashboard has no lifecycle event feed")
    // Operator, 2026-12-07: a card title that fits, and no Environment row (the Service always reports Production).
    #expect(text.contains("stateCard(\"File Wait\""), "The Waiting For File Completion card is titled File Wait")
    #expect(!text.contains("(\"Environment\","), "The Service panel has no Environment row")
    // UI-001 slice 12: the slow-operation graph loads on its own, never with the periodic refresh.
    #expect(text.contains("TorrentCoreMacSlowOperationsPanel(session: session)"), "The Dashboard shows the graph")
    #expect(text.contains("session.refreshSlowOperations("), "The graph loads through its own session call")
    #expect(text.contains("searchTitle: \"Refresh\""), "The graph has its own Refresh")
    #expect(text.contains("TorrentCoreMacFilterButtons("), "The graph has Clear Filters and Reset Filters (B-09)")
    #expect(text.contains(".onChange(of: filters) { _, value in value.save() }"), "The graph saves its filters")
    let card = try #require(text.range(of: "private struct TorrentCoreMacStatCard: View {"))
    let cardEnd = try #require(text.range(of: "\n}\n", range: card.upperBound..<text.endIndex))
    let cardText = text[card.lowerBound..<cardEnd.lowerBound]
    for piece in [
        "title.uppercased()", ".torrentCoreFont(.caption, weight: .bold)", "TorrentCoreMacTheme.accent",
        ".lineLimit(1)", ".help(title)",
    ] {
        #expect(cardText.contains(piece), "Stat card header: \(piece)")
    }
}
