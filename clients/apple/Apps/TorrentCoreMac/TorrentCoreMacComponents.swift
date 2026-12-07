import AppKit
import SwiftUI
import TorrentCoreAPI
import TorrentCoreFeatures

/// The one colour definition for TorrentCore Native (UI-001 slice 2, Native UI Baseline: Colours).
/// Views use these roles, never a literal colour; `nativeViewsUseThemeRolesInsteadOfLiteralColours` enforces it.
enum TorrentCoreMacTheme {
    /// Accent for selection, prominent buttons, checked checkboxes, and decorative headings.
    static let accent = Color.orange
    static let warning = Color.orange
    static let error = Color.red
    static let success = Color.green
    static let productionEnvironment = Color.blue
    static let testEnvironment = Color.red
    /// Connections that are neither Production nor Test (TorrentCore only; the baseline has no role for them).
    static let unclassifiedEnvironment = Color.gray
    /// States that are still in progress (Connecting, Restarting); blue is reserved for Production.
    static let inProgress = Color.secondary

    /// Content area behind tables, forms, and lists: a slightly warm off-white in light mode (#FBF9F6), the system
    /// control background in dark mode.
    static let contentBackground = Color(nsColor: NSColor(name: NSColor.Name("TorrentCoreContentBackground")) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? .controlBackgroundColor
            : NSColor(srgbRed: 0xFB / 255.0, green: 0xF9 / 255.0, blue: 0xF6 / 255.0, alpha: 1)
    })

    static func environment(_ environment: TorrentCoreConnectionEnvironment) -> Color {
        switch environment {
        case .production: productionEnvironment
        case .test: testEnvironment
        case .unclassified: unclassifiedEnvironment
        }
    }
}

extension View {
    /// Content-area background: warm in light mode, no table row stripes, and scroll views and forms show the shared
    /// background instead of their own.
    func torrentCoreContentBackground() -> some View {
        scrollContentBackground(.hidden)
            .alternatingRowBackgrounds(.disabled)
            .background(TorrentCoreMacTheme.contentBackground)
    }
}

/// Operator text size (UI-001 slice 3, Native UI Baseline: Text Size). Views name a text style through
/// `torrentCoreFont`, never a fixed font or size, so every text follows the Text Size setting. At Standard each style is
/// exactly the macOS style; at other sizes it is the macOS size of that style times the setting's factor. Every font
/// is made here; `nativeViewsUseSharedTextStylesInsteadOfFixedFonts` enforces it.
enum TorrentCoreMacText {
    /// Per-Mac storage of the Text Size setting, beside the Appearance setting.
    static let textSizeStorageKey = "TorrentCore.Mac.TextSize.v1"
    /// macOS size of a table column header title, used for column titles.
    static let columnTitlePointSize = 11.0
    /// macOS size of the body style, used for text without a style of its own (table cells, sidebar rows).
    static let bodyPointSize = 13.0

    static func textSize(rawValue: String) -> TorrentCoreTextSize {
        TorrentCoreTextSize(rawValue: rawValue) ?? .defaultValue
    }

    static func font(
        _ style: Font.TextStyle,
        scale: Double,
        weight: Font.Weight? = nil,
        monospaced: Bool = false
    ) -> Font {
        var font = scale == 1 ? standardFont(style) : scaledFont(style, scale: scale)
        if let weight { font = font.weight(weight) }
        if monospaced { font = font.monospaced() }
        return font
    }

    /// A symbol drawn at a fixed macOS point size (help icons, large status icons), times the setting's factor.
    static func font(pointSize: Double, scale: Double, weight: Font.Weight = .regular) -> Font {
        .system(size: pointSize * scale, weight: weight)
    }

    /// A column title: unchanged at Standard, otherwise the header size times the setting's factor.
    static func columnTitle(_ title: String, scale: Double) -> Text {
        scale == 1 ? Text(title) : Text(title).font(.system(size: columnTitlePointSize * scale))
    }

    /// Font for text without a style of its own; `nil` at Standard leaves the macOS default in place.
    static func rootFont(scale: Double) -> Font? {
        scale == 1 ? nil : .system(size: bodyPointSize * scale)
    }

    /// Buttons, pickers, and fields follow the text size in the control sizes macOS offers.
    static func controlSize(for textSize: TorrentCoreTextSize) -> ControlSize {
        switch textSize {
        case .smaller: .small
        case .standard: .regular
        case .large, .larger: .large
        case .largest: .extraLarge
        }
    }

    private static func standardFont(_ style: Font.TextStyle) -> Font {
        switch style {
        case .largeTitle: .largeTitle
        case .title: .title
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption
        case .caption2: .caption2
        default: .body
        }
    }

    private static func scaledFont(_ style: Font.TextStyle, scale: Double) -> Font {
        let base = NSFont.preferredFont(forTextStyle: appKitStyle(style)).pointSize
        return .system(size: base * scale, weight: style == .headline ? .bold : .regular)
    }

    private static func appKitStyle(_ style: Font.TextStyle) -> NSFont.TextStyle {
        switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

private struct TorrentCoreTextScaleKey: EnvironmentKey {
    static let defaultValue = 1.0
}

extension EnvironmentValues {
    /// Factor of the operator's Text Size setting, set once at each window root.
    var torrentCoreTextScale: Double {
        get { self[TorrentCoreTextScaleKey.self] }
        set { self[TorrentCoreTextScaleKey.self] = newValue }
    }
}

private struct TorrentCoreMacFontModifier: ViewModifier {
    let style: Font.TextStyle
    let weight: Font.Weight?
    let monospaced: Bool
    @Environment(\.torrentCoreTextScale) private var scale

    func body(content: Content) -> some View {
        content.font(TorrentCoreMacText.font(style, scale: scale, weight: weight, monospaced: monospaced))
    }
}

private struct TorrentCoreMacPointSizeFontModifier: ViewModifier {
    let pointSize: Double
    let weight: Font.Weight
    @Environment(\.torrentCoreTextScale) private var scale

    func body(content: Content) -> some View {
        content.font(TorrentCoreMacText.font(pointSize: pointSize, scale: scale, weight: weight))
    }
}

extension View {
    /// Applies a text style that follows the operator's Text Size setting.
    func torrentCoreFont(
        _ style: Font.TextStyle,
        weight: Font.Weight? = nil,
        monospaced: Bool = false
    ) -> some View {
        modifier(TorrentCoreMacFontModifier(style: style, weight: weight, monospaced: monospaced))
    }

    /// Applies a symbol size given in macOS points at Standard, following the Text Size setting.
    func torrentCoreFont(pointSize: Double, weight: Font.Weight = .regular) -> some View {
        modifier(TorrentCoreMacPointSizeFontModifier(pointSize: pointSize, weight: weight))
    }

    /// Applies the Text Size setting at a window root: the scale for `torrentCoreFont`, the font for text without a
    /// style, and the control size.
    func torrentCoreTextSize(_ textSize: TorrentCoreTextSize) -> some View {
        environment(\.torrentCoreTextScale, textSize.scale)
            .font(TorrentCoreMacText.rootFont(scale: textSize.scale))
            .controlSize(TorrentCoreMacText.controlSize(for: textSize))
    }
}

enum TorrentCoreMacErrorPresenter {
    static func message(_ error: any Error) -> String {
        if let localized = error as? LocalizedError,
           let description = localized.errorDescription
        {
            return description
        }
        return error.localizedDescription
    }
}

struct TorrentCoreMacPhaseBanner: View {
    let phase: TorrentCoreFeaturePhase
    let lastSuccessfulAt: Date?

    var body: some View {
        switch phase {
        case .idle, .current:
            EmptyView()
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(lastSuccessfulAt == nil ? "Loading…" : "Refreshing…")
            }
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("state.loading")
        case let .stale(message):
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Showing last-known information")
                        .fontWeight(.semibold)
                    Text(message)
                        .torrentCoreFont(.caption)
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .foregroundStyle(TorrentCoreMacTheme.warning)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TorrentCoreMacTheme.warning.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("state.stale")
        }
    }
}

struct TorrentCoreMacMetric: View {
    let title: String
    let value: String
    var systemImage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let systemImage {
                Label(title, systemImage: systemImage)
                    .torrentCoreFont(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(title)
                    .torrentCoreFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .torrentCoreFont(.title3, weight: .semibold)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct TorrentCoreMacProcessingPausedOverlay: View {
    let hostStatus: TorrentCoreHostStatus

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.regularMaterial)
                .contentShape(Rectangle())

            VStack(spacing: 12) {
                Image(systemName: isRestarting ? "arrow.clockwise.circle.fill" : "pause.circle.fill")
                    .torrentCoreFont(pointSize: 38)
                    .foregroundStyle(isRestarting ? TorrentCoreMacTheme.inProgress : TorrentCoreMacTheme.warning)
                Text(isRestarting ? "Restarting Torrent Processing" : "Torrent Processing Paused")
                    .torrentCoreFont(.title2, weight: .semibold)
                // The Service sends both sentences (UI-001 A-03); Native keeps no wording of its own.
                if let message = hostStatus.torrentProcessingMessage {
                    Text(message)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 520)
                }
                if let reason = hostStatus.vpnConnectionReasonMessage {
                    Text(reason)
                        .torrentCoreFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(28)
        }
        .accessibilityIdentifier("vpn.processingPaused")
    }

    private var isRestarting: Bool {
        hostStatus.vpnConnectionPhase == "Activating"
    }
}

struct TorrentCoreMacDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        LabeledContent(label) {
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}

private struct TorrentCoreMacTrailingOverlayModifier<OverlayContent: View>: ViewModifier {
    let isPresented: Bool
    @Binding var width: Double
    let overlayContent: () -> OverlayContent
    @State private var dragStartWidth: Double?
    @State private var liveWidth: Double?
    @State private var isResizeHandleHovered = false

    private var displayedWidth: Double {
        TorrentCoreMacTableSupport.clampedOverlayWidth(liveWidth ?? width)
    }

    func body(content: Content) -> some View {
        content.overlay(alignment: .trailing) {
            if isPresented {
                overlayContent()
                    .frame(width: displayedWidth)
                    .frame(maxHeight: .infinity)
                    .background(.regularMaterial)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(
                                isResizeHandleHovered
                                    ? TorrentCoreMacTheme.accent.opacity(0.14)
                                    : .clear
                            )
                            .frame(width: 12)
                            .contentShape(Rectangle())
                            .overlay(alignment: .leading) { Divider() }
                            .onContinuousHover { phase in
                                switch phase {
                                case .active:
                                    isResizeHandleHovered = true
                                    NSCursor.resizeLeftRight.set()
                                case .ended:
                                    isResizeHandleHovered = false
                                    NSCursor.arrow.set()
                                }
                            }
                            .gesture(
                                DragGesture()
                                    .onChanged { value in
                                        if dragStartWidth == nil {
                                            dragStartWidth = width
                                        }
                                        liveWidth = TorrentCoreMacTableSupport
                                            .clampedOverlayWidth(
                                                (dragStartWidth ?? width)
                                                    - value.translation.width
                                            )
                                    }
                                    .onEnded { _ in
                                        if let liveWidth {
                                            width = TorrentCoreMacTableSupport
                                                .clampedOverlayWidth(liveWidth)
                                        }
                                        liveWidth = nil
                                        dragStartWidth = nil
                                    }
                            )
                            .torrentCoreHelp("Drag to resize details")
                    }
                    .shadow(color: .black.opacity(0.18), radius: 12, x: -4)
                    .contentShape(Rectangle())
                    .zIndex(1)
                    .onDisappear { NSCursor.arrow.set() }
            }
        }
    }
}

private struct TorrentCoreMacFixedTrailingOverlayModifier<OverlayContent: View>: ViewModifier {
    let isPresented: Bool
    let width: CGFloat
    let overlayContent: () -> OverlayContent

    func body(content: Content) -> some View {
        content.overlay(alignment: .trailing) {
            if isPresented {
                overlayContent()
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .background(.regularMaterial)
                    .overlay(alignment: .leading) { Divider() }
                    .shadow(color: .black.opacity(0.18), radius: 12, x: -4)
                    .contentShape(Rectangle())
                    .zIndex(1)
            }
        }
    }
}

extension View {
    func torrentCoreTrailingOverlay<OverlayContent: View>(
        isPresented: Bool,
        width: Binding<Double>,
        @ViewBuilder content: @escaping () -> OverlayContent
    ) -> some View {
        modifier(
            TorrentCoreMacTrailingOverlayModifier(
                isPresented: isPresented,
                width: width,
                overlayContent: content
            )
        )
    }

    func torrentCoreTrailingOverlay<OverlayContent: View>(
        isPresented: Bool,
        width: CGFloat,
        @ViewBuilder content: @escaping () -> OverlayContent
    ) -> some View {
        modifier(
            TorrentCoreMacFixedTrailingOverlayModifier(
                isPresented: isPresented,
                width: width,
                overlayContent: content
            )
        )
    }
}

/// ⌘R inside a sheet, where the main toolbar's Refresh cannot be reached; it has no button of its own, as the baseline
/// keeps Refresh in the toolbar only (UI-001 slice 5, B-07).
struct TorrentCoreMacRefreshShortcut: View {
    let action: () -> Void

    var body: some View {
        Button("Refresh Sheet", action: action)
            .keyboardShortcut("r", modifiers: .command)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }
}

// MARK: - Overlay pieces (UI-001 slice 9, as TVMaze's overlay components)

/// A hover note that also works inside overlays (UI-001 slice 9, B-18; TVMaze NUI-066). The overlays sit on top of a
/// table, and macOS shows no `.help` tooltip there; this note opens as a small popover after the pointer rests on the
/// control and closes when it leaves. A click or key press while the pointer is on the control closes it (or stops it
/// opening) before the control acts, so the note is never still open while a sheet opens or the view changes. An
/// empty text shows nothing.
private struct TorrentCoreMacHoverNoteModifier: ViewModifier {
    let text: String
    @State private var isShown = false
    @State private var showTask: Task<Void, Never>?
    @State private var eventMonitor: Any?

    func body(content: Content) -> some View {
        content
            .onHover { isInside in
                cancelShowing()
                guard isInside, !text.isEmpty else {
                    isShown = false
                    stopWatchingEvents()
                    return
                }
                watchEvents()
                showTask = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    guard !Task.isCancelled else {
                        return
                    }
                    isShown = true
                }
            }
            .onChange(of: text) { _, newText in
                if newText.isEmpty {
                    cancelShowing()
                    isShown = false
                }
            }
            .onDisappear {
                cancelShowing()
                isShown = false
                stopWatchingEvents()
            }
            .popover(isPresented: $isShown, arrowEdge: .bottom) {
                Text(text)
                    .torrentCoreFont(.callout)
                    .frame(maxWidth: 280, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
            }
            .accessibilityHint(text)
    }

    private func cancelShowing() {
        showTask?.cancel()
        showTask = nil
    }

    /// While the pointer is on the control, a mouse-down or key press closes the note before the event reaches the
    /// control; the event itself goes on unchanged.
    private func watchEvents() {
        stopWatchingEvents()
        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
        ) { event in
            MainActor.assumeIsolated {
                cancelShowing()
                isShown = false
            }
            return event
        }
    }

    private func stopWatchingEvents() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
    }
}

extension View {
    /// Hover note for a control inside an overlay; outside overlays `.help` works and stays in use.
    func torrentCoreHelp(_ text: String) -> some View {
        modifier(TorrentCoreMacHoverNoteModifier(text: text))
    }
}

/// Overlay heading (UI-001 slice 9, B-15; TVMaze NUI-036): the item's name, or its record type when it has none, with
/// a grey subtitle of record type and state joined by " · ".
struct TorrentCoreMacOverlayTitle: View {
    let title: String
    let subtitle: String
    var help: TorrentCoreHelpContent?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .torrentCoreFont(.headline)
                    .lineLimit(2)
                    .textSelection(.enabled)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .torrentCoreFont(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            if let help {
                TorrentCoreMacHelpButton(content: help, isInOverlay: true)
            }
        }
    }

    /// The name, or the record type when the name is blank.
    static func name(_ name: String?, or recordType: String) -> String {
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? recordType : trimmed
    }

    /// The non-blank parts joined with " · ".
    static func subtitle(_ parts: String...) -> String {
        parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

/// A headed group in an overlay, in a tinted box (UI-001 slice 9, TUI-015).
struct TorrentCoreMacOverlayGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).torrentCoreFont(.headline)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// The Related Data group at the top of an overlay (UI-001 slice 9, TUI-016, TUI-034): one link per related view.
struct TorrentCoreMacRelatedData<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        TorrentCoreMacOverlayGroup(title: "Related Data") {
            TorrentCoreMacWrappingRow().callAsFunction { content() }
        }
    }
}

/// The action groups at the bottom of an overlay (UI-001 slice 9, TUI-016): "Actions", then "Remove". Buttons wrap to
/// the overlay's width; an action that does not apply stays visible, greyed, with a hover note saying why.
struct TorrentCoreMacOverlayActions<Content: View>: View {
    var title = "Actions"
    @ViewBuilder let content: () -> Content

    var body: some View {
        TorrentCoreMacOverlayGroup(title: title) {
            TorrentCoreMacWrappingRow().callAsFunction { content() }
        }
    }
}

/// Lays its children out left to right, starting a new row when the next one does not fit.
struct TorrentCoreMacWrappingRow: Layout {
    var spacing = 8.0

    init(spacing: Double = 8) {
        self.spacing = spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * Double(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width = 0.0
        var height = 0.0
    }

    private func arrange(width: Double, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let widthWithItem = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty, widthWithItem > width {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty {
            rows.append(current)
        }
        return rows
    }
}

/// The field rows of an overlay group (UI-001 slice 9, TUI-024): labels in a fixed left column, each value
/// left-aligned beside its label, as TVMaze's overlays.
struct TorrentCoreMacOverlayFields<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 9) {
            content()
        }
    }
}

/// The label column of an overlay field row.
private struct TorrentCoreMacOverlayFieldLabel: View {
    let label: String

    var body: some View {
        Text(label)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .frame(width: 125, alignment: .leading)
    }
}

/// One overlay field: label left, value left-aligned beside it, wrapping when long.
struct TorrentCoreMacOverlayField: View {
    let label: String
    let value: String
    let accessibilityIdentifier: String?

    init(_ label: String, _ value: String, accessibilityIdentifier: String? = nil) {
        self.label = label
        self.value = value
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    var body: some View {
        GridRow(alignment: .firstTextBaseline) {
            TorrentCoreMacOverlayFieldLabel(label: label)
            Text(value.isEmpty ? TorrentCoreDisplayFormatter.missing : value)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(accessibilityIdentifier ?? "")
        }
    }
}

/// An ID or hash field: the value with a copy icon after it, showing "Copied" briefly (UI-001 slice 9, TUI-024,
/// B-17). Copy is unavailable when there is no value.
struct TorrentCoreMacOverlayCopyableField: View {
    let label: String
    let value: String?
    let accessibilityIdentifier: String

    init(_ label: String, _ value: String?, accessibilityIdentifier: String) {
        self.label = label
        self.value = value
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    private var copyValue: String? {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == TorrentCoreDisplayFormatter.missing ? nil : trimmed
    }

    var body: some View {
        GridRow(alignment: .firstTextBaseline) {
            TorrentCoreMacOverlayFieldLabel(label: label)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(copyValue ?? TorrentCoreDisplayFormatter.missing)
                    .textSelection(.enabled)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                TorrentCoreMacCopyButton(
                    label: label,
                    value: copyValue,
                    accessibilityIdentifier: accessibilityIdentifier
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A long overlay value (callback summary, log message, magnet): the label on its own line, with any field action
/// beside it, and the value under it, wrapping left-aligned, optionally capped at a number of lines.
struct TorrentCoreMacOverlayLongField<Accessory: View>: View {
    let label: String
    let value: String
    var lineLimit: Int?
    @ViewBuilder let accessory: () -> Accessory

    init(
        _ label: String,
        _ value: String,
        lineLimit: Int? = nil,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.label = label
        self.value = value
        self.lineLimit = lineLimit
        self.accessory = accessory
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TorrentCoreMacOverlayFieldLabel(label: label)
                accessory()
            }
            Text(value.isEmpty ? TorrentCoreDisplayFormatter.missing : value)
                .textSelection(.enabled)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension TorrentCoreMacOverlayLongField where Accessory == EmptyView {
    init(_ label: String, _ value: String, lineLimit: Int? = nil) {
        self.init(label, value, lineLimit: lineLimit) { EmptyView() }
    }
}

/// The copy icon beside an overlay value; it shows "Copied" for two seconds after copying.
struct TorrentCoreMacCopyButton: View {
    let label: String
    let value: String?
    let accessibilityIdentifier: String

    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        Button {
            copyToPasteboard()
        } label: {
            if copied {
                Label("Copied", systemImage: "checkmark")
                    .labelStyle(.titleAndIcon)
            } else {
                Image(systemName: "doc.on.doc")
            }
        }
        .buttonStyle(.borderless)
        .disabled(value == nil)
        .torrentCoreHelp(copied ? "" : "Copy \(label)")
        .accessibilityLabel(copied ? "Copied \(label)" : "Copy \(label)")
        .accessibilityIdentifier(accessibilityIdentifier)
        .onDisappear {
            resetTask?.cancel()
        }
    }

    private func copyToPasteboard() {
        guard let value else {
            return
        }
        resetTask?.cancel()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        copied = pasteboard.setString(value, forType: .string)
        guard copied else {
            return
        }
        resetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else {
                return
            }
            copied = false
        }
    }
}

// MARK: - Sidebars

/// The width range of a sidebar the operator drags (UI-001 slice 10, TUI-035, TUI-046).
struct TorrentCoreMacSidebarWidth {
    let initial: Double
    let minimum: Double
    let maximum: Double

    /// Service Settings and Settings sections, as TVMaze's section sidebars.
    static let sections = TorrentCoreMacSidebarWidth(initial: 190, minimum: 140, maximum: 320)
    /// The main navigation sidebar, as TVMaze's.
    static let navigation = TorrentCoreMacSidebarWidth(initial: 220, minimum: 190, maximum: 280)

    func clamped(_ width: Double) -> Double {
        guard width.isFinite else { return initial }
        return min(maximum, max(minimum, width))
    }
}

/// A sidebar beside its content with one shared drag handle on the divider (UI-001 slice 10, TUI-035, TUI-046; TVMaze
/// `TVMazeMacSectionSplit`). Each use remembers its own width under `widthKey`. It is a plain stack, not a split
/// view, so the main window keeps the macOS 27 fix for restored split constraints.
struct TorrentCoreMacSidebarSplit<Sidebar: View, Detail: View>: View {
    @AppStorage private var storedWidth: Double
    @State private var liveWidth: Double?
    @State private var dragStartWidth: Double?
    @State private var isResizeHandleHovered = false
    private let width: TorrentCoreMacSidebarWidth
    private let handleHelp: String
    private let isSidebarPresented: Bool
    private let sidebar: Sidebar
    private let detail: Detail

    init(
        widthKey: String,
        width: TorrentCoreMacSidebarWidth = .sections,
        handleHelp: String = "Drag to resize the sections list",
        isSidebarPresented: Bool = true,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) {
        _storedWidth = AppStorage(wrappedValue: width.initial, widthKey)
        self.width = width
        self.handleHelp = handleHelp
        self.isSidebarPresented = isSidebarPresented
        self.sidebar = sidebar()
        self.detail = detail()
    }

    private var displayedWidth: Double { liveWidth ?? width.clamped(storedWidth) }

    var body: some View {
        HStack(spacing: 0) {
            if isSidebarPresented {
                sidebar
                    .listStyle(.sidebar)
                    .frame(width: displayedWidth)
                Divider()
                    .overlay {
                        Rectangle()
                            .fill(isResizeHandleHovered ? TorrentCoreMacTheme.accent.opacity(0.14) : .clear)
                            .frame(width: 9)
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active:
                                    isResizeHandleHovered = true
                                    NSCursor.resizeLeftRight.set()
                                case .ended:
                                    isResizeHandleHovered = false
                                    NSCursor.arrow.set()
                                }
                            }
                            .gesture(
                                DragGesture(coordinateSpace: .global)
                                    .onChanged { value in
                                        if dragStartWidth == nil { dragStartWidth = displayedWidth }
                                        liveWidth = width.clamped(
                                            (dragStartWidth ?? displayedWidth) + value.translation.width
                                        )
                                    }
                                    .onEnded { _ in
                                        if let liveWidth { storedWidth = liveWidth }
                                        liveWidth = nil
                                        dragStartWidth = nil
                                    }
                            )
                            .help(handleHelp)
                    }
                    .zIndex(1)
            }
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onDisappear { NSCursor.arrow.set() }
    }
}
