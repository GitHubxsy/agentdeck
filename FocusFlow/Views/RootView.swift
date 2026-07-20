import SwiftUI

enum AppTab: Hashable {
    case deck
    case activity
    case settings
}

enum SheetDestination: Identifiable, Hashable {
    case prompt(prefill: String, depth: ReasoningDepth)

    var id: String { "prompt" }
}

struct RootView: View {
    @Environment(AgentDeckStore.self) private var store
    @Environment(AppIntentRouter.self) private var intentRouter
    @State private var selectedTab: AppTab = .deck
    @State private var sheet: SheetDestination?

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                DeckView {
                    sheet = .prompt(prefill: "", depth: store.reasoningDepth)
                }
                .navigationDestination(for: UUID.self) { id in
                    AgentDetailView(agentID: id)
                }
            }
            .tabItem { Label("Deck", systemImage: "square.grid.2x2.fill") }
            .tag(AppTab.deck)

            NavigationStack {
                ActivityView()
            }
            .tabItem { Label("Activity", systemImage: "waveform.path.ecg") }
            .badge(store.attentionCount)
            .tag(AppTab.activity)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("Settings", systemImage: "slider.horizontal.3") }
            .tag(AppTab.settings)
        }
        .tint(DeckTheme.accent)
        .sheet(item: $sheet) { destination in
            switch destination {
            case let .prompt(prefill, depth):
                PromptComposerView(prefill: prefill, initialDepth: depth)
            }
        }
        .onChange(of: intentRouter.request) { _, request in
            guard let request else { return }
            selectedTab = .deck
            switch request.destination {
            case .deck:
                break
            case let .compose(prefill, depth):
                sheet = .prompt(prefill: prefill, depth: depth)
            }
            intentRouter.consume(request)
        }
    }
}

enum DeckTheme {
    static let background = Color(red: 0.985, green: 0.985, blue: 0.975)
    static let panel = Color(red: 0.94, green: 0.955, blue: 0.975)
    static let raised = Color(red: 0.90, green: 0.92, blue: 0.95)
    static let accent = Color(red: 0.77, green: 1.0, blue: 0.02)
    static let cyan = Color(red: 0.40, green: 0.69, blue: 1.0)
    static let purple = Color(red: 0.66, green: 0.54, blue: 1.0)
    static let headline = Color(red: 0.61, green: 0.75, blue: 0.92)
}

#Preview {
    RootView()
        .environment(AgentDeckStore())
        .environment(AppIntentRouter.shared)
        .preferredColorScheme(.light)
}
