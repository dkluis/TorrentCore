import SwiftUI
import TorrentCoreAPI
import TorrentCoreFeatures

struct TorrentCoreMacConnectionView: View {
    let session: TorrentCoreFeatureSession

    @State private var selectedProfileID: UUID?
    @State private var name = ""
    @State private var address = ""
    @State private var environment = TorrentCoreConnectionEnvironment.unclassified
    @State private var isCreating = false
    @State private var isWorking = false
    /// The result of Test Connection for the entered address, shown in the status row until the selection or the
    /// address changes (UI-001 slice 10, TUI-042).
    @State private var testResult: TestResult?
    @Environment(TorrentCoreMacMessageCenter.self) private var messages
    @State private var profilePendingDeletion: TorrentCoreConnectionProfile?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            connectionEditor
        }
    }

    /// Page heading (UI-001 slice 10, TUI-003; wording agreed 2026-12-07).
    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                TorrentCoreMacHelpSectionTitle(
                    title: "Connection",
                    content: TorrentCoreHelpCatalog.Connection.currentEndpoint
                )
                .torrentCoreFont(.title2, weight: .semibold)
                Text("Saved connections from this Mac to TorrentCore Services.")
                    .torrentCoreFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding()
    }

    private var connectionEditor: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(session.preferences.profiles, selection: $selectedProfileID) { profile in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.name)
                            Text(profile.environment.displayName)
                                .torrentCoreFont(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(TorrentCoreMacTheme.environment(profile.environment))
                            Text(profile.baseURL.absoluteString)
                                .torrentCoreFont(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if profile.id == session.preferences.activeProfileID {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(TorrentCoreMacTheme.success)
                                .accessibilityLabel("Active connection")
                        }
                    }
                    .tag(profile.id)
                    .accessibilityIdentifier("connection.row.\(profile.id.uuidString)")
                }
                .accessibilityIdentifier("connection.list")

                Divider()

                HStack {
                    Button {
                        beginNewConnection()
                    } label: {
                        Label("New Connection", systemImage: "plus")
                    }
                    .accessibilityIdentifier("connection.new")

                    Spacer()

                    Button(role: .destructive) {
                        profilePendingDeletion = selectedProfile
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .disabled(selectedProfile == nil || isWorking)
                    .accessibilityIdentifier("connection.delete")
                }
                .padding(10)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 330)

            Divider()

            Form {
                Section {
                    TextField("Name", text: $name)
                        .accessibilityIdentifier("connection.name")
                    LabeledContent {
                        TextField(
                            "Service Address",
                            text: $address,
                            prompt: Text("http://hostname:7033")
                        )
                            .labelsHidden()
                            .textContentType(.URL)
                            .accessibilityLabel("Service Address")
                            .accessibilityIdentifier("connection.address")
                    } label: {
                        TorrentCoreMacHelpLabel(
                            content: TorrentCoreHelpCatalog.Connection.serviceBaseURL
                        )
                    }
                    Text("Enter an HTTP or HTTPS hostname or IP address with an optional port. The connection can be saved while its LAN or VPN is unavailable.")
                        .torrentCoreFont(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Environment", selection: $environment) {
                        ForEach(TorrentCoreConnectionEnvironment.allCases) { environment in
                            Text(environment.displayName).tag(environment)
                        }
                    }
                    .accessibilityIdentifier("connection.environment")
                    if environment == .unclassified {
                        Text("Choose Production or Test before saving this connection.")
                            .torrentCoreFont(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    connectionStatus
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("connection.status")
                }

                Section {
                    HStack {
                        Button("Test Connection") {
                            testConnection()
                        }
                        .disabled(isWorking || address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("connection.test")
                        .help(TorrentCoreHelpCatalog.Connection.test.summary)

                        Button("Use Connection") {
                            activateSelectedConnection()
                        }
                        .disabled(isWorking || selectedProfile == nil)
                        .accessibilityIdentifier("connection.activate")

                        Spacer()

                        Button("Save & Connect") {
                            saveAndConnect()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            isWorking
                                || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || environment == .unclassified
                        )
                        .accessibilityIdentifier("connection.save")
                        .help(TorrentCoreHelpCatalog.Connection.save.summary)
                    }
                }
            }
            .formStyle(.grouped)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            initializeSelectionIfNeeded()
        }
        .task {
            guard session.activeProfile != nil else {
                return
            }
            await session.refresh(.connection)
        }
        .onChange(of: selectedProfileID) { _, _ in
            loadSelectedProfile()
        }
        .onChange(of: address) { _, _ in
            testResult = nil
        }
        .onChange(of: session.preferences.profiles) { _, profiles in
            if let selectedProfileID,
               !profiles.contains(where: { $0.id == selectedProfileID })
            {
                self.selectedProfileID = session.preferences.activeProfileID
            }
        }
        .confirmationDialog(
            "Delete Connection?",
            isPresented: Binding(
                get: { profilePendingDeletion != nil },
                set: { if !$0 { profilePendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Connection", role: .destructive) {
                deletePendingConnection()
            }
            Button("Cancel", role: .cancel) {
                profilePendingDeletion = nil
            }
        } message: {
            if let profilePendingDeletion {
                Text("Delete “\(profilePendingDeletion.name)” from this Mac? TorrentCore.Service is not changed.")
            }
        }
    }

    /// Describes the selected connection (UI-001 slice 10, TUI-042; wording agreed 2026-12-07): a Test Connection
    /// result first, then the live state of the connection in use, "Not in use" for another saved one, and
    /// "Not saved" for a new one.
    @ViewBuilder
    private var connectionStatus: some View {
        if let testResult {
            switch testResult {
            case let .passed(status):
                Label(
                    "Test passed: \(TorrentCoreDisplayFormatter.serviceIdentity(status))",
                    systemImage: "checkmark.circle.fill"
                )
                .foregroundStyle(TorrentCoreMacTheme.success)
            case let .failed(reason):
                Label("Test failed: \(reason)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(TorrentCoreMacTheme.error)
            }
        } else if isCreating || selectedProfile == nil {
            Label("Not saved", systemImage: "network")
                .foregroundStyle(.secondary)
        } else if selectedProfileID != session.preferences.activeProfileID {
            Label("Not in use", systemImage: "network")
                .foregroundStyle(.secondary)
        } else {
            connectionState
        }
    }

    @ViewBuilder
    private var connectionState: some View {
        switch session.connectionState {
        case .noProfile:
            Label("No active connection", systemImage: "network")
                .foregroundStyle(.secondary)
        case .notConnected:
            Label("Not connected", systemImage: "network")
                .foregroundStyle(.secondary)
        case .connecting:
            HStack {
                ProgressView()
                    .controlSize(.small)
                Text("Connecting…")
            }
        case .connected:
            VStack(alignment: .leading, spacing: 4) {
                Label("Connected", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(TorrentCoreMacTheme.success)
                if let status = session.hostStatus.value {
                    Text(TorrentCoreDisplayFormatter.serviceIdentity(status))
                        .torrentCoreFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        case let .offline(_, attemptedAt, message):
            VStack(alignment: .leading, spacing: 4) {
                Label("Offline", systemImage: "network.slash")
                    .foregroundStyle(TorrentCoreMacTheme.warning)
                Text(message)
                    .torrentCoreFont(.caption)
                Text("Last attempted \(TorrentCoreDisplayFormatter.timestamp(attemptedAt))")
                    .torrentCoreFont(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var selectedProfile: TorrentCoreConnectionProfile? {
        guard let selectedProfileID else {
            return nil
        }
        return session.preferences.profiles.first { $0.id == selectedProfileID }
    }

    private func initializeSelectionIfNeeded() {
        guard selectedProfileID == nil, !isCreating else {
            return
        }
        selectedProfileID = session.preferences.activeProfileID
            ?? session.preferences.profiles.first?.id
        if selectedProfileID == nil {
            beginNewConnection()
        } else {
            loadSelectedProfile()
        }
    }

    private func loadSelectedProfile() {
        guard let profile = selectedProfile else {
            if !isCreating {
                name = ""
                address = ""
            }
            return
        }
        isCreating = false
        name = profile.name
        address = profile.baseURL.absoluteString
        environment = profile.environment
        testResult = nil
    }

    private func beginNewConnection() {
        selectedProfileID = nil
        isCreating = true
        name = ""
        address = ""
        environment = .unclassified
        testResult = nil
    }

    private func testConnection() {
        isWorking = true
        testResult = nil
        Task {
            defer { isWorking = false }
            do {
                let status = try await session.testConnection(address: address)
                let serviceName = status.serviceName ?? "TorrentCore.Service"
                testResult = .passed(status)
                messages.show(.success, "Connected to \(serviceName) at the entered address.")
            } catch {
                let reason = TorrentCoreMacErrorPresenter.message(error)
                testResult = .failed(reason)
                messages.show(.error, reason)
            }
        }
    }

    private func saveAndConnect() {
        isWorking = true
        testResult = nil
        Task {
            defer { isWorking = false }
            do {
                let profile: TorrentCoreConnectionProfile
                if let selectedProfileID, !isCreating {
                    profile = try await session.updateProfile(
                        id: selectedProfileID,
                        name: name,
                        address: address,
                        environment: environment
                    )
                    try await session.selectProfile(id: profile.id)
                } else {
                    profile = try await session.addProfile(
                        name: name,
                        address: address,
                        environment: environment,
                        makeActive: true
                    )
                }
                self.selectedProfileID = profile.id
                isCreating = false
                await session.refresh(.connection)

                if session.connectionState.isConnected {
                    messages.show(.success, "Saved and connected to \(profile.name).")
                } else {
                    messages.show(.warning, "The connection was saved, but the service is currently unavailable.")
                }
            } catch {
                messages.show(.error, TorrentCoreMacErrorPresenter.message(error))
            }
        }
    }

    private func activateSelectedConnection() {
        guard let selectedProfile else {
            return
        }
        isWorking = true
        testResult = nil
        Task {
            defer { isWorking = false }
            do {
                try await session.selectProfile(id: selectedProfile.id)
                await session.refresh(.connection)
                if session.connectionState.isConnected {
                    messages.show(.success, "Connected to \(selectedProfile.name).")
                } else {
                    messages.show(.warning, "\(selectedProfile.name) is selected but currently unavailable.")
                }
            } catch {
                messages.show(.error, TorrentCoreMacErrorPresenter.message(error))
            }
        }
    }

    private func deletePendingConnection() {
        guard let profile = profilePendingDeletion else {
            return
        }
        profilePendingDeletion = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await session.removeProfile(id: profile.id)
                selectedProfileID = session.preferences.activeProfileID
                if selectedProfileID == nil {
                    beginNewConnection()
                }
                messages.show(.success, "Deleted \(profile.name) from this Mac.")
            } catch {
                messages.show(.error, TorrentCoreMacErrorPresenter.message(error))
            }
        }
    }
}

private extension TorrentCoreMacConnectionView {
    enum TestResult {
        case passed(TorrentCoreHostStatus)
        case failed(String)
    }
}
