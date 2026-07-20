import AppIntents

enum IntentReasoningDepth: String, AppEnum {
    case quick
    case balanced
    case deep
    case maximum

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Reasoning Depth"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .quick: "Quick",
        .balanced: "Balanced",
        .deep: "Deep",
        .maximum: "Maximum"
    ]

    var value: ReasoningDepth {
        switch self {
        case .quick: .quick
        case .balanced: .balanced
        case .deep: .deep
        case .maximum: .maximum
        }
    }
}

struct StartAgentIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Coding Agent"
    static let description = IntentDescription("Open AgentDeck with a prepared coding task.")
    static let openAppWhenRun = true

    @Parameter(title: "Prompt")
    var prompt: String

    @Parameter(title: "Reasoning", default: .balanced)
    var reasoning: IntentReasoningDepth

    static var parameterSummary: some ParameterSummary {
        Summary("Start an agent for \(\.$prompt) with \(\.$reasoning) reasoning")
    }

    func perform() async throws -> some IntentResult {
        await AppIntentRouter.shared.open(
            .compose(prefill: prompt, depth: reasoning.value)
        )
        return .result()
    }
}

struct OpenAgentDeckIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Agent Deck"
    static let description = IntentDescription("Open the live coding agent controller.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await AppIntentRouter.shared.open(.deck)
        return .result()
    }
}

struct AgentDeckShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartAgentIntent(),
            phrases: [
                "Start a coding agent with \(.applicationName)",
                "Give Codex a task with \(.applicationName)"
            ],
            shortTitle: "Start Agent",
            systemImageName: "sparkles"
        )

        AppShortcut(
            intent: OpenAgentDeckIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Show my coding agents in \(.applicationName)"
            ],
            shortTitle: "Open Agent Deck",
            systemImageName: "square.grid.2x2.fill"
        )
    }
}
