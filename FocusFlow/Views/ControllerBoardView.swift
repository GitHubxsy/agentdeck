import SwiftUI

struct ControllerBoardView: View {
    @Environment(AgentDeckStore.self) private var store
    let showComposer: () -> Void
    @State private var feedback: ControlFeedback?
    @State private var feedbackTask: Task<Void, Never>?
    @State private var isShowingSkills = false
    @State private var isTouchActive = false

    private var visibleAgents: [AgentSession] {
        Array(store.agents.prefix(4))
    }

    var body: some View {
        ZStack {
            ControllerShell()

            VStack(spacing: 10) {
                HStack(spacing: 9) {
                    SkillJoystick(notify: showFeedback)
                    agentKey(at: 0)
                    agentKey(at: 1)
                    ReasoningKnob(notify: showFeedback)
                }

                HStack(spacing: 9) {
                    agentKey(at: 2)
                    agentKey(at: 3)
                    ControllerActionKey(symbol: "plus", label: "New", tint: .white, action: openComposer)
                    ControllerActionKey(symbol: "arrow.clockwise", label: "Retry", tint: .white, action: retry)
                }

                HStack(spacing: 9) {
                    ControllerActionKey(symbol: "bolt.fill", label: "Accept", tint: .white, action: accept)
                    ControllerActionKey(symbol: "checkmark.circle", label: "Done", tint: .white, action: accept)
                    ControllerActionKey(symbol: "xmark.circle", label: "Reject", tint: .white, action: reject)
                    ControllerActionKey(symbol: "arrow.triangle.branch", label: "Refactor", tint: .white, action: refactor)
                }

                HStack(spacing: 9) {
                    TouchButton(isActive: isTouchActive, action: touch)
                    VoiceCommandKey(action: openVoiceComposer)
                    ControllerActionKey(symbol: "gearshape.2", label: "Skills", tint: .white) {
                        isShowingSkills = true
                        showFeedback("Choose a skill", symbol: "gearshape.2.fill")
                    }
                }
            }
            .padding(.horizontal, 24)
        }
        .frame(height: 342)
        .overlay(alignment: .top) {
            if let feedback {
                ControlFeedbackPill(feedback: feedback)
                    .offset(y: -9)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .confirmationDialog("Run a skill", isPresented: $isShowingSkills, titleVisibility: .visible) {
            ForEach(DeckSkill.allCases) { skill in
                Button(skill.title) { run(skill) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The selected skill will run on \(store.selectedAgent?.name ?? "the selected agent").")
        }
        .onDisappear { feedbackTask?.cancel() }
    }

    @ViewBuilder
    private func agentKey(at index: Int) -> some View {
        if visibleAgents.indices.contains(index) {
            AgentHardwareKey(agent: visibleAgents[index])
        } else {
            EmptyAgentHardwareKey(index: index, action: openComposer)
        }
    }

    private func accept() {
        store.approveSelected()
        Haptics.success(enabled: store.hapticsEnabled)
        showFeedback("Changes accepted", symbol: "checkmark.seal.fill", tint: .green)
    }

    private func reject() {
        store.rejectSelected()
        Haptics.impact(enabled: store.hapticsEnabled)
        showFeedback("Output rejected", symbol: "xmark.circle.fill", tint: .red)
    }

    private func retry() {
        store.retrySelected()
        Haptics.impact(enabled: store.hapticsEnabled)
        showFeedback("Agent retrying", symbol: "arrow.clockwise.circle.fill", tint: .blue)
    }

    private func refactor() {
        run(.refactor)
    }

    private func run(_ skill: DeckSkill) {
        showFeedback("\(skill.title) started", symbol: skill.symbol, tint: .blue)
        Task { await store.run(skill) }
    }

    private func openComposer() {
        Haptics.impact(enabled: store.hapticsEnabled)
        showFeedback("New agent", symbol: "plus.circle.fill")
        showComposer()
    }

    private func openVoiceComposer() {
        Haptics.impact(enabled: store.hapticsEnabled)
        showFeedback("Voice prompt ready", symbol: "mic.circle.fill", tint: .blue)
        showComposer()
    }

    private func touch() {
        isTouchActive.toggle()
        store.selectedLayer = store.selectedLayer % 6 + 1
        Haptics.selection(enabled: store.hapticsEnabled)
        showFeedback("Layer \(store.selectedLayer) active", symbol: "square.stack.3d.up.fill")
    }

    private func showFeedback(_ text: String, symbol: String, tint: Color = DeckTheme.accent) {
        let item = ControlFeedback(text: text, symbol: symbol, tint: tint)
        feedbackTask?.cancel()
        withAnimation(.snappy(duration: 0.25)) { feedback = item }
        feedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, feedback?.id == item.id else { return }
            withAnimation(.easeOut(duration: 0.2)) { feedback = nil }
        }
    }
}

private struct EmptyAgentHardwareKey: View {
    let index: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: "circle.dotted")
                    .font(.headline.weight(.black))
                Text("A\(index + 1)")
                    .font(.system(size: 9, weight: .black, design: .rounded))
            }
            .foregroundStyle(.black.opacity(0.32))
            .frame(width: 60, height: 58)
            .background(AgentStatus.idle.color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.8), lineWidth: 2))
            .shadow(color: .black.opacity(0.08), radius: 3, y: 2)
        }
        .buttonStyle(HardwareKeyButtonStyle())
        .accessibilityLabel("Empty agent slot \(index + 1), start a new agent")
        .accessibilityIdentifier("empty-agent-\(index + 1)")
    }
}

private struct ControlFeedback: Identifiable {
    let id = UUID()
    let text: String
    let symbol: String
    let tint: Color
}

private struct ControlFeedbackPill: View {
    let feedback: ControlFeedback

    var body: some View {
        Label(feedback.text, systemImage: feedback.symbol)
            .font(.caption.weight(.bold))
            .foregroundStyle(.black.opacity(0.76))
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(feedback.tint, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.9), lineWidth: 2))
            .shadow(color: feedback.tint.opacity(0.35), radius: 9, y: 4)
            .accessibilityAddTraits(.isStaticText)
    }
}

private struct ControllerShell: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white, Color(red: 0.84, green: 0.86, blue: 0.87)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: .black.opacity(0.2), radius: 22, y: 14)

            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(.white.opacity(0.9), lineWidth: 5)
                .padding(8)

            ForEach(Corner.allCases) { corner in
                Screw()
                    .frame(width: 11, height: 11)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
                    .padding(18)
            }
        }
        .frame(width: 322, height: 326)
    }
}

private enum Corner: CaseIterable, Identifiable {
    case topLeading, topTrailing, bottomLeading, bottomTrailing

    var id: Self { self }

    var alignment: Alignment {
        switch self {
        case .topLeading: .topLeading
        case .topTrailing: .topTrailing
        case .bottomLeading: .bottomLeading
        case .bottomTrailing: .bottomTrailing
        }
    }
}

private struct Screw: View {
    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [.white, .gray, .black.opacity(0.7)],
                    center: .topLeading,
                    startRadius: 1,
                    endRadius: 8
                )
            )
            .overlay {
                Rectangle()
                    .fill(.black.opacity(0.45))
                    .frame(width: 7, height: 1)
                    .rotationEffect(.degrees(-35))
            }
    }
}

private struct AgentHardwareKey: View {
    @Environment(AgentDeckStore.self) private var store
    let agent: AgentSession

    var body: some View {
        NavigationLink(value: agent.id) {
            VStack(spacing: 4) {
                Image(systemName: agent.status.symbol)
                    .font(.headline.weight(.black))
                Text(agent.name.replacingOccurrences(of: "Agent ", with: "A"))
                    .font(.system(size: 9, weight: .black, design: .rounded))
            }
            .foregroundStyle(.black.opacity(0.68))
            .frame(width: 60, height: 58)
            .background(agent.status.color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        store.selectedAgentID == agent.id ? DeckTheme.accent : .white.opacity(0.8),
                        lineWidth: store.selectedAgentID == agent.id ? 4 : 2
                    )
            }
            .shadow(color: agent.status.color.opacity(0.75), radius: 9)
        }
        .buttonStyle(HardwareKeyButtonStyle())
        .simultaneousGesture(TapGesture().onEnded { store.select(agent) })
        .accessibilityLabel("\(agent.name), \(agent.status.title), \(agent.task)")
        .accessibilityIdentifier("agent-\(agent.id.uuidString)")
    }
}

private struct ControllerActionKey: View {
    let symbol: String
    let label: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.headline.weight(.bold))
                Text(label)
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.black.opacity(0.66))
            .frame(width: 60, height: 55)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.black.opacity(0.07)))
            .shadow(color: .black.opacity(0.13), radius: 3, y: 3)
        }
        .buttonStyle(HardwareKeyButtonStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier("control-\(label.lowercased())")
    }
}

private struct ReasoningKnob: View {
    @Environment(AgentDeckStore.self) private var store
    let notify: (String, String, Color) -> Void

    var body: some View {
        Button(action: advance) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.gray.opacity(0.35), .black],
                            center: .topLeading,
                            startRadius: 2,
                            endRadius: 31
                        )
                    )
                Capsule()
                    .fill(.white.opacity(0.65))
                    .frame(width: 4, height: 19)
                    .offset(y: -13)
                    .rotationEffect(.degrees(Double(store.reasoningDepth.rawValue) * 62 - 90))
                Image(systemName: "brain.head.profile")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.85))
                Text(store.reasoningDepth.title.prefix(1))
                    .font(.system(size: 8, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .offset(y: 17)
            }
            .frame(width: 60, height: 60)
            .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
        }
        .buttonStyle(HardwareKeyButtonStyle())
        .accessibilityLabel("Reasoning: \(store.reasoningDepth.title)")
        .accessibilityIdentifier("control-reasoning")
    }

    private func advance() {
        let next = (store.reasoningDepth.rawValue + 1) % ReasoningDepth.allCases.count
        store.reasoningDepth = ReasoningDepth(rawValue: next) ?? .balanced
        Haptics.selection(enabled: store.hapticsEnabled)
        notify("Reasoning: \(store.reasoningDepth.title)", "brain.head.profile", DeckTheme.purple)
    }
}

private struct SkillJoystick: View {
    @Environment(AgentDeckStore.self) private var store
    let notify: (String, String, Color) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.72))
                .frame(width: 60, height: 60)
            Circle()
                .fill(LinearGradient(colors: [.gray, .white], startPoint: .bottom, endPoint: .top))
                .frame(width: 40, height: 40)
                .shadow(color: .black.opacity(0.2), radius: 3, y: 3)
            Image(systemName: "move.3d")
                .font(.caption.weight(.bold))
                .foregroundStyle(.black.opacity(0.55))
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Task { await store.run(.test) }
            Haptics.selection(enabled: store.hapticsEnabled)
            notify("Test started", DeckSkill.test.symbol, .blue)
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Run test skill")
    }
}

private struct TouchButton: View {
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(isActive ? DeckTheme.accent : .black)
                .frame(width: 50, height: 50)
                .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 2))
                .shadow(color: isActive ? DeckTheme.accent.opacity(0.55) : .black.opacity(0.2), radius: 7)
                .frame(width: 60)
        }
        .buttonStyle(HardwareKeyButtonStyle())
        .accessibilityLabel("Switch programmable layer")
        .accessibilityIdentifier("control-touch")
    }
}

private struct VoiceCommandKey: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "mic.fill")
                .font(.title3.weight(.bold))
                .foregroundStyle(.black.opacity(0.6))
                .frame(width: 129, height: 55)
                .background(.white.gradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(.black.opacity(0.07)))
                .shadow(color: .black.opacity(0.13), radius: 3, y: 3)
        }
        .buttonStyle(HardwareKeyButtonStyle())
        .accessibilityLabel("Voice prompt")
        .accessibilityIdentifier("control-voice")
    }
}

private struct HardwareKeyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .offset(y: configuration.isPressed ? 3 : 0)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.snappy(duration: 0.16), value: configuration.isPressed)
    }
}
