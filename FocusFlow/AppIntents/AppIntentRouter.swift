import Foundation
import Observation

enum IntentDestination: Equatable {
    case deck
    case compose(prefill: String, depth: ReasoningDepth)
}

struct IntentRequest: Equatable {
    let id = UUID()
    let destination: IntentDestination
}

@MainActor
@Observable
final class AppIntentRouter {
    static let shared = AppIntentRouter()
    var request: IntentRequest?

    private init() {}

    func open(_ destination: IntentDestination) {
        request = IntentRequest(destination: destination)
    }

    func consume(_ request: IntentRequest) {
        guard self.request?.id == request.id else { return }
        self.request = nil
    }
}
