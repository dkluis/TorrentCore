import SwiftUI
import TorrentCoreFeatures

@main
@MainActor
struct TorrentCoreMacApp: App {
    @State private var session: TorrentCoreFeatureSession
    @AppStorage(TorrentCoreMacAppearance.storageKey)
    private var appearanceRawValue = TorrentCoreMacAppearance.system.rawValue
    @AppStorage(TorrentCoreMacText.textSizeStorageKey)
    private var textSizeRawValue = TorrentCoreTextSize.defaultValue.rawValue
    private let usesFixtures: Bool
    private let usesCompactWindowFixture: Bool

    init() {
        TorrentCoreMacTableColumnSizing.install()
        let arguments = ProcessInfo.processInfo.arguments
        let usesLargeFixtures = arguments.contains(
            "--torrentcore-ui-large-fixtures"
        )
        let usesFixtures = usesLargeFixtures
            || arguments.contains("--torrentcore-ui-fixtures")
        self.usesFixtures = usesFixtures
        usesCompactWindowFixture = arguments.contains(
            "--torrentcore-ui-compact-window"
        )
        if usesFixtures {
            [
                "TorrentCore.Mac.Torrents.Columns.v1",
                "TorrentCore.Mac.History.Columns.v1",
                "TorrentCore.Mac.Logs.Columns.v1",
                "TorrentCore.Mac.Peers.Columns.v1",
                "TorrentCore.Mac.Trackers.Columns.v1",
            ].forEach(UserDefaults.standard.removeObject(forKey:))
            UserDefaults.standard.set(
                arguments.contains("--torrentcore-ui-connection-start")
                    ? TorrentCoreMacDestination.connection.rawValue
                    : TorrentCoreMacDestination.dashboard.rawValue,
                forKey: "TorrentCore.Mac.SelectedDestination.v1"
            )
        }
        if usesLargeFixtures {
            UserDefaults.standard.set(
                TorrentCoreTablePageSize.twentyFive.rawValue,
                forKey: "TorrentCore.Mac.Torrents.PageSize.v1"
            )
            UserDefaults.standard.set(
                50,
                forKey: "TorrentCore.Mac.History.PageSize.v1"
            )
            UserDefaults.standard.set(
                50,
                forKey: "TorrentCore.Mac.Logs.PageSize.v1"
            )
        }
        let session: TorrentCoreFeatureSession
        if usesFixtures,
           let fixtureSession = try? TorrentCoreFixtureEnvironment.makeSession(
               largeCollections: usesLargeFixtures
           )
        {
            session = fixtureSession
        } else {
            session = TorrentCoreFeatureSession()
        }
        _session = State(initialValue: session)
    }

    var body: some Scene {
        Window("TorrentCore", id: "main") {
            TorrentCoreMacContentView(session: session)
                .torrentCoreTextSize(textSize)
                .tint(TorrentCoreMacTheme.accent)
                .preferredColorScheme(appearance.colorScheme)
        }
        .defaultSize(
            width: usesCompactWindowFixture ? 1_000 : 1_580,
            height: usesCompactWindowFixture ? 650 : 760
        )
        .defaultPosition(.center)
        .restorationBehavior(usesFixtures ? .disabled : .automatic)
        .commands {
            TorrentCoreMacWindowCommands()
            TorrentCoreMacSidebarCommands()
            TorrentCoreMacNavigationCommands()
            TorrentCoreMacInspectorCommands()
            ToolbarCommands()
            TorrentCoreMacTextSizeCommands()
        }

        Settings {
            TorrentCoreMacSettingsView(session: session)
                .torrentCoreTextSize(textSize)
                .tint(TorrentCoreMacTheme.accent)
                .preferredColorScheme(appearance.colorScheme)
        }
    }

    private var appearance: TorrentCoreMacAppearance {
        TorrentCoreMacAppearance(rawValue: appearanceRawValue) ?? .system
    }

    private var textSize: TorrentCoreTextSize {
        TorrentCoreMacText.textSize(rawValue: textSizeRawValue)
    }
}

/// View menu text size commands (UI-001 slice 3, Native UI Baseline: Text Size). They save at once, like the Settings
/// picker. Actual Size has no shortcut, as in TVMaze.
private struct TorrentCoreMacTextSizeCommands: Commands {
    @AppStorage(TorrentCoreMacText.textSizeStorageKey)
    private var textSizeRawValue = TorrentCoreTextSize.defaultValue.rawValue

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Divider()
            Button("Make Text Bigger") { setTextSize(textSize.bigger) }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(textSize.bigger == nil)
            Button("Make Text Smaller") { setTextSize(textSize.smaller) }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(textSize.smaller == nil)
            Button("Actual Size") { setTextSize(.standard) }
                .disabled(textSize == .standard)
        }
    }

    private var textSize: TorrentCoreTextSize {
        TorrentCoreMacText.textSize(rawValue: textSizeRawValue)
    }

    private func setTextSize(_ newSize: TorrentCoreTextSize?) {
        guard let newSize, newSize != textSize else { return }
        textSizeRawValue = newSize.rawValue
    }
}

private struct TorrentCoreMacWindowCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Show Main Window") {
                openWindow(id: "main")
            }
            .keyboardShortcut("n", modifiers: .command)
        }
    }
}
