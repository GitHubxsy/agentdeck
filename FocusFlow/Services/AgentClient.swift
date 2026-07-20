import Foundation

struct RemoteAgentSession: Sendable {
    let id: String
    let threadID: String
    let turnID: String
}

struct RemoteAgentSnapshot: Sendable {
    let status: AgentStatus
    let progress: Double
    let message: String
    let hasPendingApproval: Bool
}

struct BridgeHealth: Decodable, Sendable {
    let status: String
    let codex: String
    let workspace: String
}

protocol AgentClient: Sendable {
    var isLive: Bool { get }
    func health() async throws -> BridgeHealth
    func start(prompt: String, depth: ReasoningDepth) async throws -> RemoteAgentSession
    func snapshot(remoteID: String) async throws -> RemoteAgentSnapshot
    func approve(remoteID: String) async throws
    func reject(remoteID: String) async throws
    func retry(remoteID: String) async throws
    func perform(_ skill: DeckSkill, remoteID: String) async throws
}

struct DemoAgentClient: AgentClient {
    let isLive = false

    func health() async throws -> BridgeHealth {
        BridgeHealth(status: "demo", codex: "demo", workspace: "")
    }

    func start(prompt: String, depth: ReasoningDepth) async throws -> RemoteAgentSession {
        try await Task.sleep(for: .milliseconds(350))
        return RemoteAgentSession(id: UUID().uuidString, threadID: "demo", turnID: "demo")
    }

    func snapshot(remoteID: String) async throws -> RemoteAgentSnapshot {
        RemoteAgentSnapshot(status: .complete, progress: 1, message: "Demo complete", hasPendingApproval: false)
    }

    func approve(remoteID: String) async throws {}
    func reject(remoteID: String) async throws {}
    func retry(remoteID: String) async throws {}

    func perform(_ skill: DeckSkill, remoteID: String) async throws {
        try await Task.sleep(for: .milliseconds(250))
    }
}

actor CodexBridgeClient: AgentClient {
    nonisolated let isLive = true
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 35
        configuration.timeoutIntervalForResource = 45
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.connectionProxyDictionary = [:]
        session = URLSession(configuration: configuration)
    }

    func health() async throws -> BridgeHealth {
        try await request(path: "/v1/health", method: "GET", body: Optional<EmptyBody>.none)
    }

    func start(prompt: String, depth: ReasoningDepth) async throws -> RemoteAgentSession {
        let response: BridgeTask = try await request(
            path: "/v1/tasks",
            method: "POST",
            body: StartTaskBody(
                prompt: prompt,
                effort: depth.bridgeValue,
                workspace: BridgeConfiguration.current.workspace.nilIfEmpty
            )
        )
        guard let threadID = response.threadId, let turnID = response.turnId else {
            throw BridgeClientError.invalidResponse
        }
        return RemoteAgentSession(id: response.id, threadID: threadID, turnID: turnID)
    }

    func snapshot(remoteID: String) async throws -> RemoteAgentSnapshot {
        let response: BridgeTask = try await request(
            path: "/v1/tasks/\(remoteID)",
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return RemoteAgentSnapshot(
            status: response.status.agentStatus,
            progress: response.progress,
            message: response.message,
            hasPendingApproval: response.approval != nil
        )
    }

    func approve(remoteID: String) async throws {
        let _: BridgeTask = try await action("approve", remoteID: remoteID)
    }

    func reject(remoteID: String) async throws {
        let _: BridgeTask = try await action("reject", remoteID: remoteID)
    }

    func retry(remoteID: String) async throws {
        let _: BridgeTask = try await action("retry", remoteID: remoteID)
    }

    func perform(_ skill: DeckSkill, remoteID: String) async throws {
        let _: BridgeTask = try await request(
            path: "/v1/tasks/\(remoteID)/skill",
            method: "POST",
            body: SkillBody(skill: skill.rawValue)
        )
    }

    private func action(_ action: String, remoteID: String) async throws -> BridgeTask {
        try await request(
            path: "/v1/tasks/\(remoteID)/\(action)",
            method: "POST",
            body: EmptyBody()
        )
    }

    private func request<Response: Decodable, Body: Encodable>(
        path: String,
        method: String,
        body: Body?
    ) async throws -> Response {
        let configuration = BridgeConfiguration.current
        guard let url = URL(string: path, relativeTo: configuration.baseURL)?.absoluteURL else {
            throw BridgeClientError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 35
        request.setValue("Bearer \(configuration.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw BridgeClientError.invalidResponse
            }
            guard (200..<300).contains(http.statusCode) else {
                let payload = try? JSONDecoder().decode(BridgeErrorPayload.self, from: data)
                throw BridgeClientError.server(status: http.statusCode, message: payload?.error ?? "Bridge request failed")
            }
            return try JSONDecoder().decode(Response.self, from: data)
        } catch let error as BridgeClientError {
            throw error
        } catch {
            throw BridgeClientError.transport(error.localizedDescription)
        }
    }
}

struct BridgeConfiguration: Sendable {
    static let urlKey = "bridge.baseURL"
    static let tokenKey = "bridge.token"
    static let workspaceKey = "bridge.workspace"
    static let defaultURL = "http://127.0.0.1:8765"
    static let defaultToken = "agentdeck-local-dev"

    let baseURL: URL
    let token: String
    let workspace: String

    static var current: BridgeConfiguration {
        let defaults = UserDefaults.standard
        let urlString = defaults.string(forKey: urlKey) ?? defaultURL
        return BridgeConfiguration(
            baseURL: URL(string: urlString) ?? URL(string: defaultURL)!,
            token: defaults.string(forKey: tokenKey) ?? defaultToken,
            workspace: defaults.string(forKey: workspaceKey) ?? ""
        )
    }
}

private struct StartTaskBody: Encodable {
    let prompt: String
    let effort: String
    let workspace: String?
}

private struct SkillBody: Encodable {
    let skill: String
}

private struct EmptyBody: Codable {}

private struct BridgeTask: Decodable {
    let id: String
    let threadId: String?
    let turnId: String?
    let status: BridgeTaskStatus
    let progress: Double
    let message: String
    let approval: BridgeApproval?
}

private struct BridgeApproval: Decodable {
    let method: String
    let reason: String
    let command: String?
}

private enum BridgeTaskStatus: String, Decodable {
    case idle
    case thinking
    case complete
    case needsInput
    case error

    var agentStatus: AgentStatus {
        switch self {
        case .idle: .idle
        case .thinking: .thinking
        case .complete: .complete
        case .needsInput: .needsInput
        case .error: .error
        }
    }
}

private struct BridgeErrorPayload: Decodable {
    let error: String
}

enum BridgeClientError: LocalizedError {
    case invalidURL
    case invalidResponse
    case transport(String)
    case server(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "The Bridge URL is invalid."
        case .invalidResponse: "The Bridge returned an invalid response."
        case let .transport(message): "Can't reach AgentDeck Bridge: \(message)"
        case let .server(status, message): "Bridge error \(status): \(message)"
        }
    }
}

private extension ReasoningDepth {
    var bridgeValue: String {
        switch self {
        case .quick: "quick"
        case .balanced: "balanced"
        case .deep: "deep"
        case .maximum: "maximum"
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
