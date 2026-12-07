import SwiftUI
import TorrentCoreFeatures

struct TorrentCoreMacHelpButton: View {
    let content: TorrentCoreHelpContent
    /// Inside an overlay the hover note is the popover hover note, as `.help` shows nothing over the table beneath
    /// (UI-001 slice 9, B-18).
    var isInOverlay = false

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "info.circle")
                .torrentCoreFont(pointSize: 11, weight: .medium)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Help for \(content.label)")
        .accessibilityIdentifier("help.\(identifierComponent)")
        .modifier(TorrentCoreMacHelpButtonHoverNote(text: content.summary, isInOverlay: isInOverlay,
                                                     isDetailShown: isPresented))
        .popover(isPresented: $isPresented, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 10) {
                Text(content.label)
                    .torrentCoreFont(.headline)
                Text(content.summary)
                    .torrentCoreFont(.subheadline, weight: .medium)
                Text(content.detail)
                    .torrentCoreFont(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(width: 340, alignment: .leading)
        }
    }

    private var identifierComponent: String {
        content.label
            .lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : "-" }
            .reduce(into: "") { result, character in
                if character != "-" || result.last != "-" {
                    result.append(character)
                }
            }
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}

/// The help button's hover note: `.help` outside overlays, the popover hover note inside them, and none while the
/// button's own help popover is open.
private struct TorrentCoreMacHelpButtonHoverNote: ViewModifier {
    let text: String
    let isInOverlay: Bool
    let isDetailShown: Bool

    func body(content: Content) -> some View {
        if isInOverlay {
            content.torrentCoreHelp(isDetailShown ? "" : text)
        } else {
            content.help(text)
        }
    }
}

struct TorrentCoreMacHelpLabel: View {
    let title: String
    let content: TorrentCoreHelpContent

    init(_ title: String? = nil, content: TorrentCoreHelpContent) {
        self.title = title ?? content.label
        self.content = content
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            TorrentCoreMacHelpButton(content: content)
        }
    }
}

struct TorrentCoreMacHelpSectionTitle: View {
    let title: String
    let content: TorrentCoreHelpContent

    var body: some View {
        HStack(spacing: 5) {
            Text(title)
            TorrentCoreMacHelpButton(content: content)
        }
    }
}
