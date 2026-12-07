import AppKit
import Foundation
import ObjectiveC
import SwiftUI
import TorrentCoreFeatures

enum TorrentCoreMacTableSupport {
    static let pageSizes = TorrentCoreTablePageSize.allCases.map(\.rawValue)
    static let defaultPageSize = TorrentCoreTablePageSize.defaultValue.rawValue
    static let minimumOverlayWidth = 340.0
    static let maximumOverlayWidth = 720.0

    static func page<Element>(_ values: [Element], index: Int, size: Int) -> [Element] {
        let safeSize = max(1, size)
        let safeIndex = clampedPageIndex(index, count: values.count, size: safeSize)
        let start = safeIndex * safeSize
        guard start < values.count else { return [] }
        return Array(values[start..<min(values.count, start + safeSize)])
    }

    static func maximumPageIndex(count: Int, size: Int) -> Int {
        max(0, (count - 1) / max(1, size))
    }

    static func clampedPageIndex(_ index: Int, count: Int, size: Int) -> Int {
        min(max(0, index), maximumPageIndex(count: count, size: size))
    }

    static func resultRangeLabel(count: Int, pageIndex: Int, pageSize: Int) -> String {
        guard count > 0 else { return "0 results" }
        let safeSize = max(1, pageSize)
        let safeIndex = clampedPageIndex(pageIndex, count: count, size: safeSize)
        let start = safeIndex * safeSize + 1
        let end = min(count, start + safeSize - 1)
        return "\(start.formatted())–\(end.formatted()) of \(count.formatted())"
    }

    static func clampedOverlayWidth(_ width: Double) -> Double {
        min(maximumOverlayWidth, max(minimumOverlayWidth, width))
    }
}

/// Column widths belong to the operator (Native UI Baseline, Tables; UI-001 slice 5, B-10), as in TVMaze
/// (`TVMazeMacTableColumnSizing`, TVMaze slice 15c). SwiftUI `Table` runs on an `NSTableView` with uniform column
/// autoresizing, which resizes every column whenever the table's width changes (window, sidebar, text size) and stretches
/// saved widths on launch. SwiftUI offers no setting for this, so at app start the AppKit getter and setter are exchanged
/// so that the tables behind SwiftUI `Table` report and keep "no column autoresizing". Only that table class is affected
/// (its name ends in `SwiftUIOutlineTableView`): menus, `List`, the sidebar, and other AppKit tables keep AppKit's
/// behaviour. If a future macOS renames or replaces that class, this has no effect and tables behave as SwiftUI decides.
/// A column the operator shows from the Columns menu moves after the existing columns, as TVMaze's does (Native UI
/// Baseline, Tables; UI-001 slice 6 testing).
enum TorrentCoreMacTableColumnSizing {
    /// Smallest width of any column: small enough to make any column narrow, large enough to grab its edge again.
    static let minimumWidth: CGFloat = 16

    @MainActor private static var isInstalled = false

    /// Whether a table is the one SwiftUI `Table` uses (not `List`, menus, or other AppKit tables).
    static func isSwiftUITable(_ tableView: NSTableView) -> Bool {
        NSStringFromClass(type(of: tableView)).hasSuffix("SwiftUIOutlineTableView")
    }

    @MainActor
    static func install() {
        guard !isInstalled else { return }
        isInstalled = true
        exchange(
            #selector(getter: NSTableView.columnAutoresizingStyle),
            #selector(NSTableView.torrentCore_columnAutoresizingStyle)
        )
        exchange(
            #selector(setter: NSTableView.columnAutoresizingStyle),
            #selector(NSTableView.torrentCore_setColumnAutoresizingStyle(_:))
        )
        exchange(
            #selector(setter: NSTableColumn.isHidden),
            #selector(NSTableColumn.torrentCore_setHidden(_:)),
            in: NSTableColumn.self
        )
    }

    private static func exchange(_ original: Selector, _ replacement: Selector, in type: AnyClass = NSTableView.self) {
        guard let originalMethod = class_getInstanceMethod(type, original),
              let replacementMethod = class_getInstanceMethod(type, replacement) else { return }
        method_exchangeImplementations(originalMethod, replacementMethod)
    }
}

extension NSTableView {
    /// Replaces the `columnAutoresizingStyle` getter after `TorrentCoreMacTableColumnSizing.install()`; after the
    /// exchange the inner call reaches the original getter.
    @objc fileprivate func torrentCore_columnAutoresizingStyle() -> NSTableView.ColumnAutoresizingStyle {
        TorrentCoreMacTableColumnSizing.isSwiftUITable(self)
            ? .noColumnAutoresizing
            : torrentCore_columnAutoresizingStyle()
    }

    /// Replaces the `columnAutoresizingStyle` setter after `TorrentCoreMacTableColumnSizing.install()`; after the
    /// exchange the inner call reaches the original setter.
    @objc fileprivate func torrentCore_setColumnAutoresizingStyle(_ style: NSTableView.ColumnAutoresizingStyle) {
        torrentCore_setColumnAutoresizingStyle(
            TorrentCoreMacTableColumnSizing.isSwiftUITable(self) ? .noColumnAutoresizing : style
        )
    }
}

extension NSTableColumn {
    /// Replaces the `isHidden` setter after `TorrentCoreMacTableColumnSizing.install()`; after the exchange the inner
    /// call reaches the original setter. A column the operator shows in an on-screen SwiftUI `Table` moves to the end.
    @objc fileprivate func torrentCore_setHidden(_ hidden: Bool) {
        let wasHidden = isHidden
        torrentCore_setHidden(hidden)
        guard !hidden, wasHidden,
              let tableView, tableView.window != nil,
              TorrentCoreMacTableColumnSizing.isSwiftUITable(tableView),
              let index = tableView.tableColumns.firstIndex(of: self),
              index != tableView.numberOfColumns - 1 else { return }
        tableView.moveColumn(index, toColumn: tableView.numberOfColumns - 1)
    }
}

struct TorrentCoreMacSortDescriptor<Field: Codable & Hashable>: Codable, Equatable, Identifiable {
    var field: Field
    var descending: Bool

    var id: Field { field }
}

/// A table's column list, as the shared Columns menu needs it (UI-001 slice 5, R-02).
protocol TorrentCoreMacTableColumn: CaseIterable, Identifiable where ID == String, AllCases: RandomAccessCollection {
    var title: String { get }
    var canHide: Bool { get }
    var isDefaultVisible: Bool { get }
}

/// Column title with the sort position, for example `Name ↑1`.
func torrentCoreMacSortHeaderTitle<Field>(
    _ title: String,
    field: Field,
    descriptors: [TorrentCoreMacSortDescriptor<Field>]
) -> String where Field: Codable & Hashable {
    guard let index = descriptors.firstIndex(where: { $0.field == field }) else {
        return title
    }
    return "\(title) \(descriptors[index].descending ? "↓" : "↑")\(index + 1)"
}

/// The Sort toolbar button and its sort-order popover, shared by every table (UI-001 slice 5, R-02).
struct TorrentCoreMacSortButton<Field>: View
where Field: CaseIterable & Codable & Hashable & Identifiable,
      Field.AllCases: RandomAccessCollection {
    @Binding var descriptors: [TorrentCoreMacSortDescriptor<Field>]
    let defaultDescriptors: [TorrentCoreMacSortDescriptor<Field>]
    let fieldTitle: (Field) -> String
    let accessibilityIdentifier: String

    @State private var isEditorPresented = false

    var body: some View {
        Button("Sort", systemImage: "arrow.up.arrow.down") {
            isEditorPresented.toggle()
        }
        .popover(isPresented: $isEditorPresented, arrowEdge: .top) {
            TorrentCoreMacSortEditor(
                descriptors: $descriptors,
                defaultDescriptors: defaultDescriptors,
                fieldTitle: fieldTitle,
                done: { isEditorPresented = false }
            )
        }
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

/// The Columns menu shared by every table (UI-001 slice 5, R-02).
struct TorrentCoreMacColumnsMenu<Column: TorrentCoreMacTableColumn, Row: Identifiable>: View {
    @Binding var customization: TableColumnCustomization<Row>
    let accessibilityIdentifier: String

    var body: some View {
        Menu("Columns", systemImage: "rectangle.3.group") {
            ForEach(Column.allCases) { column in
                if column.canHide {
                    Toggle(column.title, isOn: visibility(of: column))
                }
            }
            Divider()
            Button("Show All Columns") {
                for column in Column.allCases {
                    customization[visibility: column.id] = .visible
                }
            }
            Button("Restore Default Columns") {
                for column in Column.allCases {
                    customization[visibility: column.id] = .automatic
                }
            }
            Divider()
            Button("Reset Table Layout") {
                customization = .init()
            }
        }
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private func visibility(of column: Column) -> Binding<Bool> {
        Binding(
            get: {
                let visibility = customization[visibility: column.id]
                return visibility == .visible
                    || (visibility == .automatic && column.isDefaultVisible)
            },
            set: { visible in
                guard column.canHide else { return }
                customization[visibility: column.id] = visible ? .visible : .hidden
            }
        )
    }
}

/// The Export menu shared by every table (UI-001 slice 5, R-02). Tables without a selection pass no `exportSelected`.
struct TorrentCoreMacExportMenu: View {
    let hasSelection: Bool
    let resultCount: Int
    let exportSelected: (() -> Void)?
    let exportAll: () -> Void
    let accessibilityIdentifier: String

    var body: some View {
        Menu("Export", systemImage: "square.and.arrow.up") {
            if let exportSelected {
                Button(hasSelection ? "Export Selected Row (1)" : "Export Selected Row") {
                    exportSelected()
                }
                .disabled(!hasSelection)
            }
            Button("Export All Results (\(resultCount.formatted()))") {
                exportAll()
            }
            .disabled(resultCount == 0)
        }
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

/// Empty table results in the baseline's two forms (Native UI Baseline, Tables; UI-001 slice 5, B-06).
struct TorrentCoreMacEmptyResults: View {
    enum Form {
        case noRecords
        case noMatches
    }

    let items: String
    let form: Form
    let accessibilityIdentifier: String

    var body: some View {
        ContentUnavailableView(
            form == .noRecords ? "No \(items)" : "No Matching \(items)",
            systemImage: form == .noRecords ? "tray" : "line.3.horizontal.decrease.circle",
            description: Text(
                form == .noRecords
                    ? "There's nothing here yet."
                    : "Nothing matches the current filters. Try Clear Filters."
            )
        )
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

enum TorrentCoreMacSortStorage {
    static func encode<Field>(_ descriptors: [TorrentCoreMacSortDescriptor<Field>]) -> String
    where Field: Codable & Hashable {
        guard let data = try? JSONEncoder().encode(descriptors) else { return "" }
        return data.base64EncodedString()
    }

    static func decode<Field>(
        _ storedValue: String,
        as fieldType: Field.Type
    ) -> [TorrentCoreMacSortDescriptor<Field>]?
    where Field: Codable & Hashable {
        guard let data = Data(base64Encoded: storedValue) else { return nil }
        return try? JSONDecoder().decode(
            [TorrentCoreMacSortDescriptor<Field>].self,
            from: data
        )
    }
}

struct TorrentCoreMacSortEditor<Field>: View
where Field: CaseIterable & Codable & Hashable & Identifiable,
      Field.AllCases: RandomAccessCollection {
    @Binding var descriptors: [TorrentCoreMacSortDescriptor<Field>]
    let defaultDescriptors: [TorrentCoreMacSortDescriptor<Field>]
    let fieldTitle: (Field) -> String
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sort Order")
                .torrentCoreFont(.headline)
            Text("The first field has the highest priority.")
                .torrentCoreFont(.caption)
                .foregroundStyle(.secondary)

            if descriptors.isEmpty {
                Text("No sort fields")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(Array(descriptors.indices), id: \.self) { index in
                    HStack(spacing: 8) {
                        Text("\(index + 1)")
                            .monospacedDigit()
                            .frame(width: 18, alignment: .trailing)

                        Picker("Field", selection: fieldBinding(at: index)) {
                            ForEach(Field.allCases) { field in
                                Text(fieldTitle(field)).tag(field)
                                    .disabled(isFieldUsed(field, excluding: index))
                            }
                        }
                        .labelsHidden()
                        .frame(minWidth: 155)

                        Picker("Direction", selection: directionBinding(at: index)) {
                            Text("Ascending").tag(false)
                            Text("Descending").tag(true)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 170)

                        Button("Move Earlier", systemImage: "arrow.up") {
                            move(at: index, by: -1)
                        }
                        .labelStyle(.iconOnly)
                        .disabled(index == 0)

                        Button("Move Later", systemImage: "arrow.down") {
                            move(at: index, by: 1)
                        }
                        .labelStyle(.iconOnly)
                        .disabled(index == descriptors.count - 1)

                        Button("Remove Sort Field", systemImage: "minus.circle") {
                            descriptors.remove(at: index)
                        }
                        .labelStyle(.iconOnly)
                    }
                }
            }

            Divider()
            HStack {
                Menu("Add Sort Field", systemImage: "plus") {
                    ForEach(Field.allCases) { field in
                        Button(fieldTitle(field)) {
                            descriptors.append(.init(field: field, descending: false))
                        }
                        .disabled(isFieldUsed(field, excluding: nil))
                    }
                }

                Button("Restore Default Sort") {
                    descriptors = defaultDescriptors
                }

                Spacer()
                Button("Done", action: done)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(minWidth: 520)
    }

    private func fieldBinding(at index: Int) -> Binding<Field> {
        Binding(
            get: { descriptors[index].field },
            set: { field in
                guard descriptors.indices.contains(index),
                      !isFieldUsed(field, excluding: index)
                else { return }
                descriptors[index].field = field
            }
        )
    }

    private func directionBinding(at index: Int) -> Binding<Bool> {
        Binding(
            get: { descriptors[index].descending },
            set: { descending in
                guard descriptors.indices.contains(index) else { return }
                descriptors[index].descending = descending
            }
        )
    }

    private func isFieldUsed(_ field: Field, excluding excludedIndex: Int?) -> Bool {
        descriptors.enumerated().contains { index, descriptor in
            index != excludedIndex && descriptor.field == field
        }
    }

    private func move(at index: Int, by offset: Int) {
        let destination = index + offset
        guard descriptors.indices.contains(index),
              descriptors.indices.contains(destination)
        else { return }
        descriptors.swapAt(index, destination)
    }
}

struct TorrentCoreMacPaginationBar: View {
    let resultCount: Int
    @Binding var pageIndex: Int
    @Binding var pageSize: Int
    let accessibilityPrefix: String

    private var maximumPageIndex: Int {
        TorrentCoreMacTableSupport.maximumPageIndex(
            count: resultCount,
            size: pageSize
        )
    }

    var body: some View {
        HStack {
            Text(TorrentCoreMacTableSupport.resultRangeLabel(
                count: resultCount,
                pageIndex: pageIndex,
                pageSize: pageSize
            ))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("\(accessibilityPrefix).resultRange")

            Spacer()

            Picker("Rows", selection: $pageSize) {
                ForEach(TorrentCoreMacTableSupport.pageSizes, id: \.self) { size in
                    Text(size.formatted()).tag(size)
                }
            }
            .frame(width: 120)
            .accessibilityIdentifier("\(accessibilityPrefix).pageSize")

            Button {
                pageIndex = max(0, pageIndex - 1)
            } label: {
                Label("Previous", systemImage: "chevron.left")
            }
            .disabled(pageIndex == 0)
            .accessibilityIdentifier("\(accessibilityPrefix).previousPage")

            Button {
                pageIndex = min(maximumPageIndex, pageIndex + 1)
            } label: {
                Label("Next", systemImage: "chevron.right")
            }
            .disabled(pageIndex >= maximumPageIndex)
            .accessibilityIdentifier("\(accessibilityPrefix).nextPage")

            Text("Page \(min(pageIndex, maximumPageIndex) + 1) of \(maximumPageIndex + 1)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(10)
    }
}

enum TorrentCoreMacExportScope: String {
    case selected
    case all

    func rows<Element>(selected: Element?, all: [Element]) -> [Element] {
        switch self {
        case .selected:
            selected.map { [$0] } ?? []
        case .all:
            all
        }
    }
}

enum TorrentCoreMacTableExport {
    static func write(
        headers: [String],
        rows: [[String]],
        fileName: String,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard !headers.isEmpty else { throw TorrentCoreMacTableExportError.missingHeaders }
        guard rows.allSatisfy({ $0.count == headers.count }) else {
            throw TorrentCoreMacTableExportError.fieldCountMismatch
        }
        guard let downloadsDirectory = fileManager.urls(
            for: .downloadsDirectory,
            in: .userDomainMask
        ).first else {
            throw TorrentCoreMacTableExportError.downloadsDirectoryUnavailable
        }

        let safeFileName = sanitizedFileName(fileName)
        let fileURL = downloadsDirectory.appendingPathComponent(
            safeFileName,
            isDirectory: false
        )
        try delimitedContent(headers: headers, rows: rows).write(
            to: fileURL,
            atomically: true,
            encoding: .utf8
        )
        return fileURL
    }

    static func delimitedContent(headers: [String], rows: [[String]]) -> String {
        var lines = [headers.joined(separator: "##")]
        lines.reserveCapacity(rows.count + 1)
        lines.append(contentsOf: rows.map {
            $0.map(escapedField).joined(separator: "##")
        })
        return lines.joined(separator: "\n") + "\n"
    }

    static func timestamp(_ date: Date = Date()) -> String {
        formatter(dateFormat: "yyyyMMdd-HHmmss").string(from: date)
    }

    /// Local `yyyy-MM-dd HH:mm:ss`, as the screens show it (UI-001 slice 4); empty when there is no date.
    static func localTimestamp(_ date: Date?) -> String {
        guard let date else { return "" }
        return TorrentCoreDisplayFormatter.timestampText(date)
    }

    static func sanitizedFileName(_ value: String) -> String {
        var sanitized = String(value.map { character in
            character == "/" || character == ":" || character.isWhitespace
                ? "-"
                : character
        })
        sanitized = sanitized.replacingOccurrences(
            of: "-{2,}",
            with: "-",
            options: .regularExpression
        )
        sanitized = sanitized.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return sanitized.isEmpty ? "table-export.csv" : sanitized
    }

    private static func escapedField(_ value: String) -> String {
        let sanitized = value
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(sanitized)\""
    }

    private static func formatter(dateFormat: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = dateFormat
        return formatter
    }

}

enum TorrentCoreMacTableExportError: LocalizedError {
    case missingHeaders
    case fieldCountMismatch
    case downloadsDirectoryUnavailable

    var errorDescription: String? {
        switch self {
        case .missingHeaders: "The export has no column headers."
        case .fieldCountMismatch: "One or more export rows do not match the defined columns."
        case .downloadsDirectoryUnavailable: "The current user's Downloads directory is unavailable."
        }
    }
}

enum TorrentCoreMacNoticeKind: Equatable {
    case success
    case warning
    case error

    var title: String {
        switch self {
        case .success: "Success"
        case .warning: "Warning"
        case .error: "Error"
        }
    }

    var systemImage: String {
        switch self {
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .success: TorrentCoreMacTheme.success
        case .warning: TorrentCoreMacTheme.warning
        case .error: TorrentCoreMacTheme.error
        }
    }

    var dismissesAutomatically: Bool { self != .error }
}

struct TorrentCoreMacNotice: Identifiable, Equatable {
    let id = UUID()
    let kind: TorrentCoreMacNoticeKind
    let message: String
}

/// The window's one message box (UI-001 slice 10, B-25): every operator action reports here, green when it completed,
/// orange when it completed but a further step did not, red when it did not complete. A newer message replaces the
/// shown one. Sheets keep their own box, as the window's would sit behind them.
@MainActor
@Observable
final class TorrentCoreMacMessageCenter {
    var notice: TorrentCoreMacNotice?

    func show(_ kind: TorrentCoreMacNoticeKind, _ message: String) {
        notice = TorrentCoreMacNotice(kind: kind, message: message)
    }
}

private struct TorrentCoreMacToastModifier: ViewModifier {
    @Binding var notice: TorrentCoreMacNotice?

    func body(content: Content) -> some View {
        // Lower left of the content (operator, 2026-12-07; the baseline's upper right changes in TVMaze too).
        content
            .overlay(alignment: .bottomLeading) {
                if let notice {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: notice.kind.systemImage)
                            .torrentCoreFont(.title3)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(notice.kind.title)
                                .torrentCoreFont(.headline)
                            Text(notice.message)
                                .torrentCoreFont(.callout)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 4)

                        Button("Dismiss", systemImage: "xmark") {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                self.notice = nil
                            }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .frame(width: 390, alignment: .leading)
                    .background(
                        notice.kind.color.opacity(0.96),
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                    .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
                    .padding(.bottom, 16)
                    .padding(.leading, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(notice.kind.title): \(notice.message)")
                    .zIndex(100)
                    .task(id: notice.id) {
                        guard notice.kind.dismissesAutomatically else { return }
                        try? await Task.sleep(for: .seconds(6))
                        guard !Task.isCancelled, self.notice?.id == notice.id else { return }
                        withAnimation(.easeInOut(duration: 0.18)) {
                            self.notice = nil
                        }
                    }
                }
            }
    }
}

extension View {
    func torrentCoreToast(notice: Binding<TorrentCoreMacNotice?>) -> some View {
        modifier(TorrentCoreMacToastModifier(notice: notice))
    }
}

// MARK: - Filters (UI-001 slice 6: B-09, B-13, B-08)

/// Filters every table keeps across restarts (B-08), saved as one JSON value under the view's `Filters.v1` key.
/// The shell holds the applied filters, so they also survive leaving the view and coming back.
protocol TorrentCoreMacSavedFilters: Codable, Equatable {
    static var storageKey: String { get }
    /// The filters used when nothing has been saved yet.
    static func unsaved(defaults: UserDefaults) -> Self
}

extension TorrentCoreMacSavedFilters {
    static func saved(defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(Self.self, from: data)
        else {
            return unsaved(defaults: defaults)
        }
        return value
    }

    func save(defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}

/// From and To as TVMaze keeps them (D-25, NUI-013): the date as `yyyy-MM-dd` and the time as `HH:mm:ss`, each kept
/// exactly as entered. An empty date is "Any"; an empty time is the bound's whole-day default.
struct TorrentCoreMacDateTimeRange: Codable, Equatable, Sendable {
    var fromDate = ""
    var fromTime = ""
    var toDate = ""
    var toTime = ""

    /// Today from `00:00:00` to `23:59:59`: the default History and Logs range (TUI-030).
    static func today(_ now: Date = Date(), calendar: Calendar = .current) -> Self {
        let day = TorrentCoreMacDateTimeStorage.dateValue(now, calendar: calendar)
        return .init(fromDate: day, toDate: day)
    }

    var isAny: Bool { fromDate.isEmpty && toDate.isEmpty }

    func fromBound(calendar: Calendar = .current) -> Date? {
        TorrentCoreMacDateTimeStorage.bound(date: fromDate, time: fromTime, isUpperBound: false, calendar: calendar)
    }

    func toBound(calendar: Calendar = .current) -> Date? {
        TorrentCoreMacDateTimeStorage.bound(date: toDate, time: toTime, isUpperBound: true, calendar: calendar)
    }
}

enum TorrentCoreMacDateTimeStorage {
    static func dateValue(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return "" }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func date(fromValue value: String, calendar: Calendar = .current) -> Date? {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else { return nil }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    static func timeValue(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        guard let hour = parts.hour, let minute = parts.minute, let second = parts.second else { return "" }
        return String(format: "%02d:%02d:%02d", hour, minute, second)
    }

    static func timeComponents(fromValue value: String) -> DateComponents? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let hour = Int(parts[0]), (0...23).contains(hour),
              let minute = Int(parts[1]), (0...59).contains(minute),
              let second = Int(parts[2]), (0...59).contains(second)
        else { return nil }
        return DateComponents(hour: hour, minute: minute, second: second)
    }

    /// The time field's value: the saved time on today's date, which only its hour, minute, and second are read from.
    static func pickerDate(fromValue value: String, calendar: Calendar = .current) -> Date? {
        guard let time = timeComponents(fromValue: value),
              let hour = time.hour, let minute = time.minute, let second = time.second
        else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: second, of: Date())
    }

    /// The instant a bound applies. A To bound includes the whole stated second, and without a time the whole day,
    /// as TVMaze's `timestampBound` does.
    static func bound(date: String, time: String, isUpperBound: Bool, calendar: Calendar = .current) -> Date? {
        guard let day = self.date(fromValue: date, calendar: calendar) else { return nil }
        let dayStart = calendar.startOfDay(for: day)
        guard !time.isEmpty else {
            guard isUpperBound else { return dayStart }
            return calendar.date(byAdding: .day, value: 1, to: dayStart)?.addingTimeInterval(-0.001)
        }
        guard let parts = timeComponents(fromValue: time),
              let hour = parts.hour, let minute = parts.minute, let second = parts.second,
              let start = calendar.date(bySettingHour: hour, minute: minute, second: second, of: dayStart)
        else { return nil }
        guard isUpperBound else { return start }
        return calendar.date(byAdding: .second, value: 1, to: start)?.addingTimeInterval(-0.001)
    }
}

/// Search · Clear Filters · Reset Filters, right after the last filter field on every table (B-09), as TVMaze's
/// `TVMazeMacFilterButtons`. Return runs Search, as it did on History and Logs.
struct TorrentCoreMacFilterButtons: View {
    var canSearch = true
    /// The first button's title; the Dashboard's Slow Operations graph says "Refresh" (UI-001 slice 12).
    var searchTitle = "Search"
    var searchSystemImage: String?
    let accessibilityPrefix: String
    let search: () -> Void
    let clear: () -> Void
    let reset: () -> Void

    var body: some View {
        Group {
            if let searchSystemImage {
                Button(searchTitle, systemImage: searchSystemImage, action: search)
            } else {
                Button(searchTitle, action: search)
            }
        }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.return, modifiers: [])
            .disabled(!canSearch)
            .accessibilityIdentifier("\(accessibilityPrefix).search")
        Button("Clear Filters", action: clear)
            .help("Remove the optional filters.")
            .accessibilityIdentifier("\(accessibilityPrefix).clearFilters")
        Button("Reset Filters", action: reset)
            .help("Restore the default filters.")
            .accessibilityIdentifier("\(accessibilityPrefix).resetFilters")
    }
}

/// One date-time filter per bound (B-13, TUI-001), as TVMaze's `TVMazeMacDateTimeFilter`: a button showing
/// `yyyy-MM-dd HH:mm:ss` that opens a calendar and a time field to the second. With no time chosen the bound's
/// default shows in grey — From `00:00:00`, To `23:59:59`; with no date it shows "Any".
struct TorrentCoreMacDateTimeFilter: View {
    enum Bound {
        case from
        case to

        var defaultTime: String { self == .from ? "00:00:00" : "23:59:59" }
    }

    @Binding var date: String
    @Binding var time: String
    let bound: Bound
    let accessibilityLabel: String
    @State private var isPresented = false

    private var selectedDate: Date? { TorrentCoreMacDateTimeStorage.date(fromValue: date) }
    private var timeText: String { time.isEmpty ? bound.defaultTime : time }

    private var summary: String {
        selectedDate == nil ? "Any" : "\(date) \(timeText)"
    }

    var body: some View {
        Button { isPresented.toggle() } label: {
            HStack(spacing: 6) {
                if selectedDate != nil {
                    Text(date)
                    Text(timeText).foregroundStyle(time.isEmpty ? .secondary : .primary)
                } else {
                    Text("Any").foregroundStyle(.secondary)
                }
                Image(systemName: "calendar.badge.clock").foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .frame(minWidth: 168, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .help(bound == .from
              ? "Filter from this date and time (to the second). Without a time, the whole day from 00:00:00 is included."
              : "Filter up to this date and time (to the second). Without a time, the whole day up to 23:59:59 is included.")
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 12) {
                DatePicker(
                    "Date",
                    selection: Binding(
                        get: { selectedDate ?? Date() },
                        set: { date = TorrentCoreMacDateTimeStorage.dateValue($0) }
                    ),
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .labelsHidden()

                HStack(spacing: 8) {
                    Toggle("Time", isOn: Binding(
                        get: { !time.isEmpty },
                        set: { time = $0 ? bound.defaultTime : "" }
                    ))
                    .disabled(date.isEmpty)
                    TorrentCoreMacSecondsTimePicker(
                        date: Binding(
                            get: { TorrentCoreMacDateTimeStorage.pickerDate(fromValue: time) ?? Date() },
                            set: { time = TorrentCoreMacDateTimeStorage.timeValue($0) }
                        )
                    )
                    .disabled(time.isEmpty)
                    if time.isEmpty {
                        Text("Whole day (\(bound.defaultTime))")
                            .torrentCoreFont(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Button("Today") {
                        date = TorrentCoreMacDateTimeStorage.dateValue(Date())
                    }
                    Spacer()
                    Button("Clear") {
                        date = ""
                        time = ""
                        isPresented = false
                    }
                    Button("Done") { isPresented = false }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(14)
            .frame(width: 300)
        }
        .onChange(of: date) { _, value in if value.isEmpty { time = "" } }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(summary)
    }
}

/// A 24-hour hour-minute-second time field. SwiftUI's DatePicker cannot show seconds on macOS, so this wraps the
/// AppKit picker (text field with stepper) it is built on, as TVMaze does.
private struct TorrentCoreMacSecondsTimePicker: NSViewRepresentable {
    @Binding var date: Date
    @Environment(\.isEnabled) private var isEnabled

    func makeNSView(context: Context) -> NSDatePicker {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinuteSecond
        picker.locale = Locale(identifier: "en_GB")
        picker.isBezeled = true
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.changed(_:))
        picker.dateValue = date
        return picker
    }

    func updateNSView(_ picker: NSDatePicker, context: Context) {
        context.coordinator.parent = self
        if picker.dateValue != date { picker.dateValue = date }
        picker.isEnabled = isEnabled
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject {
        var parent: TorrentCoreMacSecondsTimePicker

        init(parent: TorrentCoreMacSecondsTimePicker) { self.parent = parent }

        @objc func changed(_ sender: NSDatePicker) {
            parent.date = sender.dateValue
        }
    }
}

/// One filter field with its label above it (B-09), as the Logs filter bar already had.
struct TorrentCoreMacFilterField<Content: View>: View {
    let title: String
    var help: TorrentCoreHelpContent?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let help {
                TorrentCoreMacHelpLabel(title, content: help)
            } else {
                Text(title)
            }
            content
        }
    }
}
