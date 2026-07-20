import SwiftUI
import UIKit

struct ReasoningDial: View {
    @Environment(AgentDeckStore.self) private var store

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("REASONING DIAL")
                        .font(.caption2.weight(.black))
                        .tracking(1.4)
                        .foregroundStyle(.secondary)
                    Text(store.reasoningDepth.title)
                        .font(.title3.weight(.bold))
                }
                Spacer()
                Gauge(value: Double(store.reasoningDepth.rawValue), in: 0...3) {
                    Text("Reasoning")
                } currentValueLabel: {
                    Image(systemName: "brain.head.profile")
                        .font(.title3.weight(.bold))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(DeckTheme.purple)
                .scaleEffect(1.15)
            }

            Slider(
                value: Binding(
                    get: { Double(store.reasoningDepth.rawValue) },
                    set: { value in
                        let rawValue = Int(value.rounded())
                        if let depth = ReasoningDepth(rawValue: rawValue), depth != store.reasoningDepth {
                            store.reasoningDepth = depth
                            Haptics.selection(enabled: store.hapticsEnabled)
                        }
                    }
                ),
                in: 0...3,
                step: 1
            )
            .tint(DeckTheme.purple)

            HStack {
                Text("QUICK")
                Spacer()
                Text("MAX")
            }
            .font(.caption2.weight(.black))
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(DeckTheme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct CommandKeys: View {
    @Environment(AgentDeckStore.self) private var store
    let showComposer: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("COMMAND KEYS")
                .font(.caption2.weight(.black))
                .tracking(1.4)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                CommandButton(title: "Accept", symbol: "checkmark", tint: .green) {
                    store.approveSelected()
                    Haptics.success(enabled: store.hapticsEnabled)
                }
                CommandButton(title: "Reject", symbol: "xmark", tint: .red) {
                    store.rejectSelected()
                    Haptics.impact(enabled: store.hapticsEnabled)
                }
                CommandButton(title: "Prompt", symbol: "mic.fill", tint: DeckTheme.cyan) {
                    showComposer()
                    Haptics.impact(enabled: store.hapticsEnabled)
                }
                CommandButton(title: "New", symbol: "plus", tint: DeckTheme.accent) {
                    showComposer()
                    Haptics.impact(enabled: store.hapticsEnabled)
                }
            }
        }
    }
}

private struct CommandButton: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.title3.weight(.black))
                    .frame(width: 42, height: 42)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .foregroundStyle(.black.opacity(0.78))
                Text(title)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(DeckTheme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct SkillPad: View {
    @Environment(AgentDeckStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SKILL JOYSTICK")
                .font(.caption2.weight(.black))
                .tracking(1.4)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(DeckSkill.allCases) { skill in
                    Button {
                        Haptics.selection(enabled: store.hapticsEnabled)
                        Task { await store.run(skill) }
                    } label: {
                        Label(skill.title, systemImage: skill.symbol)
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DeckTheme.raised, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.selectedAgent == nil)
                }
            }
        }
    }
}

struct ActivityView: View {
    @Environment(AgentDeckStore.self) private var store

    var body: some View {
        List(store.activity) { event in
            HStack(alignment: .top, spacing: 13) {
                Image(systemName: event.symbol)
                    .font(.headline)
                    .foregroundStyle(DeckTheme.accent)
                    .frame(width: 36, height: 36)
                    .background(DeckTheme.accent.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.headline)
                    Text(event.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                    Text(event.date, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 5)
            .listRowBackground(DeckTheme.panel)
        }
        .scrollContentBackground(.hidden)
        .background(DeckTheme.background)
        .navigationTitle("Activity")
        .overlay {
            if store.activity.isEmpty {
                ContentUnavailableView("No activity", systemImage: "waveform.path.ecg")
            }
        }
    }
}

struct SettingsView: View {
    @Environment(AgentDeckStore.self) private var store
    @AppStorage(BridgeConfiguration.urlKey) private var bridgeURL = BridgeConfiguration.defaultURL
    @AppStorage(BridgeConfiguration.tokenKey) private var bridgeToken = BridgeConfiguration.defaultToken
    @AppStorage(BridgeConfiguration.workspaceKey) private var bridgeWorkspace = ""
    @State private var connectionState: ConnectionState = .notTested

    var body: some View {
        @Bindable var store = store
        Form {
            Section("Codex connection") {
                LabeledContent("Mode", value: "Codex app-server")
                LabeledContent("Status") {
                    Label(connectionState.title, systemImage: connectionState.symbol)
                        .foregroundStyle(connectionState.color)
                }

                TextField("Bridge URL", text: $bridgeURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                SecureField("Bearer token", text: $bridgeToken)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                TextField("Workspace (optional)", text: $bridgeWorkspace)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button {
                    testConnection()
                } label: {
                    if connectionState == .testing {
                        HStack {
                            ProgressView()
                            Text("Testing…")
                        }
                    } else {
                        Label("Test connection", systemImage: "network")
                    }
                }
                .disabled(connectionState == .testing)

                Text("The Mac Bridge uses your local Codex login. The default URL and token are only for Simulator development on this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Deck") {
                Toggle("Haptic feedback", isOn: $store.hapticsEnabled)
                LabeledContent("Programmable layers", value: "6")
                LabeledContent("Selected layer", value: "\(store.selectedLayer)")
            }

            Section("About") {
                LabeledContent("App", value: "AgentDeck")
                LabeledContent("Version", value: "1.0")
            }
        }
        .scrollContentBackground(.hidden)
        .background(DeckTheme.background)
        .navigationTitle("Settings")
    }

    private func testConnection() {
        connectionState = .testing
        Task {
            do {
                let health = try await CodexBridgeClient().health()
                connectionState = health.status == "connected" ? .connected : .failed(health.status)
            } catch {
                connectionState = .failed(error.localizedDescription)
            }
        }
    }

    private enum ConnectionState: Equatable {
        case notTested
        case testing
        case connected
        case failed(String)

        var title: String {
            switch self {
            case .notTested: "Not tested"
            case .testing: "Testing"
            case .connected: "Connected"
            case .failed: "Unavailable"
            }
        }

        var symbol: String {
            switch self {
            case .notTested: "questionmark.circle"
            case .testing: "arrow.triangle.2.circlepath"
            case .connected: "checkmark.circle.fill"
            case .failed: "xmark.circle.fill"
            }
        }

        var color: Color {
            switch self {
            case .notTested: .secondary
            case .testing: .orange
            case .connected: .green
            case .failed: .red
            }
        }
    }
}

struct AgentDetailView: View {
    @Environment(AgentDeckStore.self) private var store
    let agentID: UUID

    var body: some View {
        Group {
            if let agent {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(statusColor(for: agent).gradient)
                                Image(systemName: agent.status.symbol)
                                    .font(.title.weight(.black))
                                    .foregroundStyle(.black.opacity(0.8))
                            }
                            .frame(width: 64, height: 64)

                            VStack(alignment: .leading, spacing: 5) {
                                Text(agent.name)
                                    .font(.title2.weight(.bold))
                                StatusLamp(status: agent.status)
                            }
                            Spacer()
                        }

                        detailPanel("TASK", value: agent.task)
                        detailPanel("BRANCH", value: agent.branch)
                        if let latestMessage = agent.latestMessage {
                            detailPanel("CODEX", value: latestMessage)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("PROGRESS")
                                Spacer()
                                Text(agent.progress, format: .percent.precision(.fractionLength(0)))
                            }
                            .font(.caption.weight(.black))
                            .foregroundStyle(.secondary)
                            ProgressView(value: agent.progress)
                                .tint(statusColor(for: agent))
                        }
                        .padding(16)
                        .background(DeckTheme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                        HStack(spacing: 12) {
                            Button {
                                store.approveSelected()
                                Haptics.success(enabled: store.hapticsEnabled)
                            } label: {
                                Label("Accept", systemImage: "checkmark")
                                    .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)

                            Button {
                                store.retrySelected()
                                Haptics.impact(enabled: store.hapticsEnabled)
                            } label: {
                                Label("Retry", systemImage: "arrow.clockwise")
                                    .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(18)
                }
            } else {
                ContentUnavailableView("Agent unavailable", systemImage: "questionmark.folder")
            }
        }
        .background(DeckTheme.background)
        .navigationTitle(agent?.name ?? "Agent")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let agent { store.select(agent) }
        }
    }

    private var agent: AgentSession? {
        store.agents.first { $0.id == agentID }
    }

    private func detailPanel(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption2.weight(.black))
                .tracking(1.3)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.body.weight(.semibold))
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(DeckTheme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func statusColor(for agent: AgentSession) -> Color {
        switch agent.status {
        case .idle: .gray
        case .thinking: DeckTheme.cyan
        case .complete: .green
        case .needsInput: .orange
        case .error: .red
        }
    }
}

@MainActor
enum Haptics {
    static func selection(enabled: Bool) {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func impact(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
