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
                Text(hostStatus.torrentProcessingMessage
                     ?? "VPN connection could not be confirmed. Torrent processing is paused.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 520)
                if let reason = reasonText {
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

    private var reasonText: String? {
        switch hostStatus.vpnConnectionReason {
        case "DirectIsp":
            "The service is using the configured direct ISP connection."
        case "InvalidResponse":
            "The VPN check returned an invalid public address."
        case "TimedOut":
            "The VPN check timed out."
        case "EndpointFailure":
            "The VPN check service could not be reached."
        case "UnexpectedFailure":
            "The VPN check failed unexpectedly."
        case "EngineActivationFailed":
            "The VPN is available, but torrent processing could not restart."
        case "EngineSuspensionFailed":
            "Torrent processing could not be paused cleanly."
        default:
            nil
        }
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
                            .help("Drag to resize details")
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

struct TorrentCoreMacCopyableDetailRow: View {
    let label: String
    let value: String?
    let accessibilityIdentifier: String

    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        LabeledContent(label) {
            VStack(alignment: .trailing, spacing: 6) {
                Text(displayValue)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)

                Button {
                    copyToPasteboard()
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(copyValue == nil)
                .accessibilityLabel(copied ? "Copied \(label)" : "Copy \(label)")
                .accessibilityIdentifier(accessibilityIdentifier)
                .help(copied ? "Copied \(label)" : "Copy \(label)")
            }
        }
        .onDisappear {
            resetTask?.cancel()
        }
    }

    private var copyValue: String? {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var displayValue: String {
        copyValue ?? TorrentCoreDisplayFormatter.missing
    }

    private func copyToPasteboard() {
        guard let copyValue else {
            return
        }
        resetTask?.cancel()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        copied = pasteboard.setString(copyValue, forType: .string)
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
