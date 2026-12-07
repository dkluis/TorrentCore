import SwiftUI
import TorrentCoreFeatures

enum TorrentCoreMacAppearance: String, CaseIterable, Identifiable {
    static let storageKey = "TorrentCore.Mac.Appearance.v1"

    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:
            "System"
        case .light:
            "Light"
        case .dark:
            "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            nil
        case .light:
            .light
        case .dark:
            .dark
        }
    }
}

/// Settings for this Mac, a main-window destination opened by ⌘, (UI-001 slice 10, TUI-043, TUI-044; TVMaze
/// `TVMazeMacSettingsView`). Edits are a draft that Save applies; leaving with unsaved edits asks to save or discard.
struct TorrentCoreMacSettingsView: View {
    enum SettingsGroup: String, CaseIterable, Identifiable {
        case appearance
        case refresh

        var id: String { rawValue }

        var title: String {
            switch self {
            case .appearance: "Appearance"
            case .refresh: "Refresh"
            }
        }

        var systemImage: String {
            switch self {
            case .appearance: "circle.lefthalf.filled"
            case .refresh: "arrow.clockwise"
            }
        }

        /// Wording agreed 2026-12-07.
        var explanation: String {
            switch self {
            case .appearance: "Choose how TorrentCore appears on this Mac."
            case .refresh: "Choose whether and how often the open view refreshes."
            }
        }
    }

    let session: TorrentCoreFeatureSession
    let dirtyChanged: (Bool) -> Void
    let registerLeaveActions: (
        @escaping @MainActor () async -> Bool,
        @escaping @MainActor () -> Void
    ) -> Void

    @Environment(TorrentCoreMacMessageCenter.self) private var messages
    @AppStorage("TorrentCore.Mac.Settings.SelectedGroup.v1")
    private var selectedGroupRawValue = SettingsGroup.appearance.rawValue
    @AppStorage(TorrentCoreMacAppearance.storageKey)
    private var appearanceRawValue = TorrentCoreMacAppearance.system.rawValue
    @AppStorage(TorrentCoreMacText.textSizeStorageKey)
    private var textSizeRawValue = TorrentCoreTextSize.defaultValue.rawValue
    @State private var draftAppearance = TorrentCoreMacAppearance.system
    @State private var draftTextSize = TorrentCoreTextSize.defaultValue
    @State private var draftAutoRefresh = true
    @State private var draftInterval = TorrentCoreRefreshInterval.defaultValue
    @State private var isSaving = false

    init(
        session: TorrentCoreFeatureSession,
        dirtyChanged: @escaping (Bool) -> Void = { _ in },
        registerLeaveActions: @escaping (
            @escaping @MainActor () async -> Bool,
            @escaping @MainActor () -> Void
        ) -> Void = { _, _ in }
    ) {
        self.session = session
        self.dirtyChanged = dirtyChanged
        self.registerLeaveActions = registerLeaveActions
    }

    var body: some View {
        TorrentCoreMacSidebarSplit(widthKey: "TorrentCore.Mac.Settings.SectionsWidth.v1") {
            List(SettingsGroup.allCases, selection: groupSelection) { group in
                Label(group.title, systemImage: group.systemImage)
                    .tag(group)
                    .accessibilityIdentifier("settings.group.\(group.rawValue)")
            }
        } detail: {
            VStack(spacing: 0) {
                header
                Divider()

                Form {
                    switch selectedGroup {
                    case .appearance:
                        appearanceSettings
                    case .refresh:
                        refreshSettings
                    }
                }
                .formStyle(.grouped)
            }
        }
        .onAppear {
            loadDraft()
            registerLeaveActions(saveSettings, revertSettings)
        }
        .onChange(of: isDirty) { _, isDirty in
            dirtyChanged(isDirty)
        }
        // View → Make Text Bigger / Smaller save at once; an unedited draft follows them.
        .onChange(of: textSizeRawValue) { oldValue, newValue in
            if draftTextSize == TorrentCoreMacText.textSize(rawValue: oldValue) {
                draftTextSize = TorrentCoreMacText.textSize(rawValue: newValue)
            }
        }
        // The toolbar Refresh menu also saves at once; an unedited draft follows it.
        .onChange(of: session.preferences.autoRefreshEnabled) { oldValue, newValue in
            if draftAutoRefresh == oldValue { draftAutoRefresh = newValue }
        }
        .onChange(of: session.preferences.refreshInterval) { oldValue, newValue in
            if draftInterval == oldValue { draftInterval = newValue }
        }
        .accessibilityIdentifier("settings.view")
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(selectedGroup.title)
                    .torrentCoreFont(.title2, weight: .semibold)
                Text(selectedGroup.explanation)
                    .torrentCoreFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isSaving {
                ProgressView()
                    .controlSize(.small)
            }
            Button("Revert", action: revertSettings)
                .disabled(!isDirty || isSaving)
                .accessibilityIdentifier("settings.revert")
            Button("Save") {
                Task { _ = await saveSettings() }
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!isDirty || isSaving)
            .accessibilityIdentifier("settings.save")
        }
        .padding()
    }

    @ViewBuilder
    private var appearanceSettings: some View {
        Section {
            Picker("Appearance", selection: $draftAppearance) {
                ForEach(TorrentCoreMacAppearance.allCases) { appearance in
                    Text(appearance.title).tag(appearance)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.appearance")

            Text("System follows the appearance selected in macOS. Light and Dark apply only to TorrentCore on this Mac.")
                .torrentCoreFont(.caption)
                .foregroundStyle(.secondary)

            Picker("Text Size", selection: $draftTextSize) {
                ForEach(TorrentCoreTextSize.allCases) { textSize in
                    Text(textSize.title).tag(textSize)
                }
            }
            .accessibilityIdentifier("settings.textSize")

            Text("Text Size applies to all TorrentCore text on this Mac. View → Make Text Bigger (⌘+) and Make Text Smaller (⌘−) change it too.")
                .torrentCoreFont(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var refreshSettings: some View {
        Section {
            Toggle("Auto Refresh", isOn: $draftAutoRefresh)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("settings.autoRefresh")

            Picker("Interval", selection: $draftInterval) {
                ForEach(TorrentCoreRefreshInterval.allCases, id: \.self) { interval in
                    Text("\(interval.rawValue) seconds").tag(interval)
                }
            }
            .disabled(!draftAutoRefresh)
            .accessibilityIdentifier("settings.refreshInterval")

            Text("Refresh applies only to the open screen while TorrentCore is in the foreground. Manual Refresh remains available when Auto Refresh is off.")
                .torrentCoreFont(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var selectedGroup: SettingsGroup {
        SettingsGroup(rawValue: selectedGroupRawValue) ?? .appearance
    }

    private var groupSelection: Binding<SettingsGroup?> {
        Binding(
            get: { selectedGroup },
            set: { if let group = $0 { selectedGroupRawValue = group.rawValue } }
        )
    }

    private var savedAppearance: TorrentCoreMacAppearance {
        TorrentCoreMacAppearance(rawValue: appearanceRawValue) ?? .system
    }

    private var savedTextSize: TorrentCoreTextSize {
        TorrentCoreMacText.textSize(rawValue: textSizeRawValue)
    }

    private var isDirty: Bool {
        draftAppearance != savedAppearance
            || draftTextSize != savedTextSize
            || draftAutoRefresh != session.preferences.autoRefreshEnabled
            || draftInterval != session.preferences.refreshInterval
    }

    private func loadDraft() {
        draftAppearance = savedAppearance
        draftTextSize = savedTextSize
        draftAutoRefresh = session.preferences.autoRefreshEnabled
        draftInterval = session.preferences.refreshInterval
        dirtyChanged(false)
    }

    @MainActor
    private func revertSettings() {
        loadDraft()
        messages.show(.success, "Reverted unsaved Settings changes.")
    }

    @MainActor
    private func saveSettings() async -> Bool {
        guard isDirty, !isSaving else { return !isDirty }
        isSaving = true
        defer { isSaving = false }
        do {
            if draftAutoRefresh != session.preferences.autoRefreshEnabled {
                try await session.setAutoRefreshEnabled(draftAutoRefresh)
            }
            if draftInterval != session.preferences.refreshInterval {
                try await session.setRefreshInterval(draftInterval)
            }
            appearanceRawValue = draftAppearance.rawValue
            textSizeRawValue = draftTextSize.rawValue
            messages.show(.success, "Saved Settings.")
            dirtyChanged(false)
            return true
        } catch {
            messages.show(.error, TorrentCoreMacErrorPresenter.message(error))
            return false
        }
    }
}
