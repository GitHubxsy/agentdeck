import SwiftUI

@main
struct AgentDeckApp: App {
    @State private var store = AgentDeckStore(client: CodexBridgeClient())
    @State private var intentRouter = AppIntentRouter.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(intentRouter)
                .preferredColorScheme(.light)
        }
    }
}
