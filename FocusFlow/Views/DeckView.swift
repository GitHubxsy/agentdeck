import SwiftUI

struct DeckView: View {
    @Environment(AgentDeckStore.self) private var store
    let showComposer: () -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 22) {
                ProductNavigation(showComposer: showComposer)
                ProductHero()
                RunCodexButton(action: showComposer)
                ControllerBoardView(showComposer: showComposer)
                LiveExecutionPanel(showComposer: showComposer)
                AgentStatusLegend()
                LayerSelector()
                ProductDescription()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 34)
        }
        .scrollIndicators(.hidden)
        .background(DeckTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct RunCodexButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "play.fill")
                    .font(.headline.weight(.black))
                    .foregroundStyle(.black)
                    .frame(width: 40, height: 40)
                    .background(DeckTheme.accent, in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("RUN CODEX TASK")
                        .font(.caption.weight(.black))
                        .tracking(1.1)
                    Text("Enter a prompt and start a real agent")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.68))
                }

                Spacer()

                Image(systemName: "arrow.up.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .foregroundStyle(.white)
            .padding(10)
            .background(.black, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.16), radius: 12, y: 7)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Run a Codex task")
        .accessibilityHint("Opens the prompt editor and starts a real Codex agent")
        .accessibilityIdentifier("run-codex-task")
    }
}

private struct LiveExecutionPanel: View {
    @Environment(AgentDeckStore.self) private var store
    let showComposer: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("LIVE EXECUTION")
                    .font(.caption2.weight(.black))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)
                Spacer()
                if let agent = store.selectedAgent {
                    StatusLamp(status: agent.status)
                } else {
                    Label("Ready", systemImage: "circle.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.green)
                }
            }

            if let agent = store.selectedAgent {
                NavigationLink(value: agent.id) {
                    HStack(spacing: 11) {
                        Image(systemName: agent.status.symbol)
                            .font(.headline.weight(.black))
                            .foregroundStyle(.black.opacity(0.7))
                            .frame(width: 38, height: 38)
                            .background(agent.status.color, in: RoundedRectangle(cornerRadius: 12))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(agent.task)
                                .font(.subheadline.weight(.bold))
                                .lineLimit(1)
                            Text(agent.latestMessage ?? agent.status.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()
                        Text(agent.progress, format: .percent.precision(.fractionLength(0)))
                            .font(.caption.weight(.black))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                ProgressView(value: agent.progress)
                    .tint(agent.status.color)
            } else {
                Button(action: showComposer) {
                    HStack(spacing: 10) {
                        Image(systemName: "terminal.fill")
                            .font(.headline)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("No task is running")
                                .font(.subheadline.weight(.bold))
                            Text("Tap here to send your first prompt to Codex.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(DeckTheme.accent)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(DeckTheme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.black.opacity(0.04)))
        .accessibilityIdentifier("live-execution")
    }
}

private struct ProductNavigation: View {
    let showComposer: () -> Void

    var body: some View {
        HStack {
            HStack(spacing: 3) {
                Image(systemName: "plus")
                Image(systemName: "diamond.fill")
                Image(systemName: "capsule.portrait.fill")
            }
            .font(.caption.weight(.black))

            Spacer()

            Text("AgentDeck")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 17)
                .padding(.vertical, 9)
                .background(.white.opacity(0.84), in: Capsule())
                .overlay(Capsule().stroke(.black.opacity(0.05)))

            Spacer()

            Button(action: showComposer) {
                Image(systemName: "plus")
                    .font(.headline.weight(.black))
                    .foregroundStyle(.black)
                    .frame(width: 38, height: 38)
                    .background(DeckTheme.accent, in: Circle())
            }
            .accessibilityLabel("New agent")
            .accessibilityIdentifier("new-agent")
        }
        .padding(.top, 6)
    }
}

private struct ProductHero: View {
    var body: some View {
        VStack(spacing: 9) {
            Text("Meet AgentDeck,\nyour AI agent controller.")
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .foregroundStyle(DeckTheme.headline)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)

            Text("Simple visuals, for complex tasks.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 4)
    }
}

private struct AgentStatusLegend: View {
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(AgentStatus.allCases, id: \.self) { status in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(status.color)
                            .frame(width: 9, height: 9)
                        Text(status.title.lowercased())
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(DeckTheme.panel, in: Capsule())
                }
            }
            .padding(.horizontal, 1)
        }
        .scrollIndicators(.hidden)
    }
}

private struct LayerSelector: View {
    @Environment(AgentDeckStore.self) private var store

    var body: some View {
        VStack(spacing: 9) {
            Text("PROGRAMMABLE LAYERS")
                .font(.caption2.weight(.black))
                .tracking(1.5)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach(1...6, id: \.self) { layer in
                    Button {
                        store.selectedLayer = layer
                        Haptics.selection(enabled: store.hapticsEnabled)
                    } label: {
                        Text("\(layer)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(store.selectedLayer == layer ? .black : .secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                store.selectedLayer == layer ? DeckTheme.accent : DeckTheme.panel,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct ProductDescription: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Agent Keys reflect the state of every assigned task, so you always know where your agents are at.")
                .font(.subheadline.weight(.semibold))
            Text("Use the tactile controls to review changes, speak a prompt, start a chat, tune reasoning, or trigger your favorite skills.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 330, alignment: .leading)
    }
}

extension AgentStatus {
    var color: Color {
        switch self {
        case .idle: Color(red: 0.82, green: 0.85, blue: 0.90)
        case .thinking: Color(red: 0.41, green: 0.66, blue: 1.0)
        case .complete: Color(red: 0.45, green: 0.91, blue: 0.69)
        case .needsInput: Color(red: 1.0, green: 0.78, blue: 0.30)
        case .error: Color(red: 1.0, green: 0.47, blue: 0.64)
        }
    }
}
