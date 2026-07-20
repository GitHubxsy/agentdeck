import Foundation
import Observation

@MainActor
@Observable
final class AgentDeckStore {
    var agents: [AgentSession]
    var selectedAgentID: UUID?
    var reasoningDepth: ReasoningDepth = .balanced
    var selectedLayer = 1
    var hapticsEnabled = true
    private(set) var activity: [ActivityEvent]

    private let client: any AgentClient
    @ObservationIgnored private var monitorTasks: [UUID: Task<Void, Never>] = [:]

    init(client: any AgentClient = CodexBridgeClient()) {
        self.client = client
        let sampleAgents = client.isLive ? [] : Self.samples
        agents = sampleAgents
        selectedAgentID = sampleAgents.first?.id
        activity = [
            ActivityEvent(
                title: "Deck connected",
                detail: client.isLive ? "Codex Bridge is ready for a connection test." : "Four demo agents are ready for commands.",
                symbol: "bolt.horizontal.circle.fill"
            )
        ]
    }

    var selectedAgent: AgentSession? {
        guard let selectedAgentID else { return nil }
        return agents.first { $0.id == selectedAgentID }
    }

    var activeCount: Int {
        agents.filter { $0.status == .thinking }.count
    }

    var attentionCount: Int {
        agents.filter { $0.status == .needsInput || $0.status == .error }.count
    }

    func select(_ agent: AgentSession) {
        selectedAgentID = agent.id
    }

    func startAgent(prompt: String, depth: ReasoningDepth) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        reasoningDepth = depth
        let agent = AgentSession(
            name: "Agent \(agents.count + 1)",
            task: trimmed,
            branch: "codex/agent-\(agents.count + 1)",
            status: .thinking,
            progress: 0.08
        )
        agents.insert(agent, at: 0)
        selectedAgentID = agent.id
        log("Agent started", detail: trimmed, symbol: "sparkles")

        do {
            let remote = try await client.start(prompt: trimmed, depth: depth)
            attach(remote, to: agent.id)
            if client.isLive {
                startMonitoring(agent.id, remoteID: remote.id)
            } else {
                await simulateProgress(for: agent.id)
            }
        } catch is CancellationError {
            return
        } catch {
            update(agent.id, status: .error, progress: 0)
            log("Agent failed", detail: error.localizedDescription, symbol: "exclamationmark.triangle.fill")
        }
    }

    func approveSelected() {
        guard let agent = selectedAgent else { return }
        guard let remoteID = agent.remoteID, client.isLive else {
            update(agent.id, status: .complete, progress: 1)
            log("Changes accepted", detail: agent.task, symbol: "checkmark.seal.fill")
            return
        }
        update(agent.id, status: .thinking, progress: max(agent.progress, 0.65))
        log("Approval sent", detail: agent.task, symbol: "checkmark.seal.fill")
        Task {
            do {
                try await client.approve(remoteID: remoteID)
                startMonitoring(agent.id, remoteID: remoteID)
            } catch {
                handle(error, for: agent.id, action: "Approval failed")
            }
        }
    }

    func rejectSelected() {
        guard let agent = selectedAgent else { return }
        guard let remoteID = agent.remoteID, client.isLive else {
            update(agent.id, status: .idle, progress: 0)
            log("Output rejected", detail: agent.name, symbol: "xmark.circle.fill")
            return
        }
        update(agent.id, status: .thinking, progress: agent.progress)
        log("Request declined", detail: agent.name, symbol: "xmark.circle.fill")
        Task {
            do {
                try await client.reject(remoteID: remoteID)
                startMonitoring(agent.id, remoteID: remoteID)
            } catch {
                handle(error, for: agent.id, action: "Reject failed")
            }
        }
    }

    func retrySelected() {
        guard let agent = selectedAgent else { return }
        update(agent.id, status: .thinking, progress: 0.12)
        log("Agent retried", detail: agent.task, symbol: "arrow.clockwise.circle.fill")
        guard let remoteID = agent.remoteID, client.isLive else {
            Task { await simulateProgress(for: agent.id) }
            return
        }
        Task {
            do {
                try await client.retry(remoteID: remoteID)
                startMonitoring(agent.id, remoteID: remoteID)
            } catch {
                handle(error, for: agent.id, action: "Retry failed")
            }
        }
    }

    func run(_ skill: DeckSkill) async {
        guard let agent = selectedAgent else { return }
        update(agent.id, status: .thinking, progress: max(agent.progress, 0.18))
        log("\(skill.title) skill", detail: "Running on \(agent.name)", symbol: skill.symbol)
        do {
            guard let remoteID = agent.remoteID else {
                throw BridgeClientError.invalidResponse
            }
            try await client.perform(skill, remoteID: remoteID)
            if client.isLive {
                startMonitoring(agent.id, remoteID: remoteID)
            } else {
                update(agent.id, status: .complete, progress: 1)
            }
        } catch is CancellationError {
            return
        } catch {
            update(agent.id, status: .error, progress: agent.progress)
        }
    }

    private func attach(_ remote: RemoteAgentSession, to id: UUID) {
        guard let index = agents.firstIndex(where: { $0.id == id }) else { return }
        agents[index].remoteID = remote.id
        agents[index].branch = "Codex \(remote.threadID.prefix(8))"
        agents[index].latestMessage = "Connected to Codex"
        agents[index].updatedAt = .now
        log("Codex connected", detail: "Thread \(remote.threadID)", symbol: "link.circle.fill")
    }

    private func startMonitoring(_ id: UUID, remoteID: String) {
        monitorTasks[id]?.cancel()
        monitorTasks[id] = Task { [weak self] in
            await self?.monitor(id, remoteID: remoteID)
        }
    }

    private func monitor(_ id: UUID, remoteID: String) async {
        while !Task.isCancelled {
            do {
                let snapshot = try await client.snapshot(remoteID: remoteID)
                apply(snapshot, to: id)
                if snapshot.status == .complete || snapshot.status == .error || snapshot.status == .idle {
                    monitorTasks[id] = nil
                    return
                }
                if snapshot.status == .needsInput {
                    log("Approval requested", detail: snapshot.message, symbol: "person.crop.circle.badge.questionmark")
                    monitorTasks[id] = nil
                    return
                }
                try await Task.sleep(for: .seconds(1))
            } catch is CancellationError {
                return
            } catch {
                handle(error, for: id, action: "Bridge disconnected")
                monitorTasks[id] = nil
                return
            }
        }
    }

    private func apply(_ snapshot: RemoteAgentSnapshot, to id: UUID) {
        guard let index = agents.firstIndex(where: { $0.id == id }) else { return }
        let previousStatus = agents[index].status
        agents[index].status = snapshot.status
        agents[index].progress = snapshot.progress
        agents[index].latestMessage = snapshot.message
        agents[index].updatedAt = .now
        if snapshot.status == .complete, previousStatus != .complete {
            log("Codex completed", detail: agents[index].task, symbol: "checkmark.circle.fill")
        }
    }

    private func handle(_ error: Error, for id: UUID, action: String) {
        update(id, status: .error, progress: 0)
        if let index = agents.firstIndex(where: { $0.id == id }) {
            agents[index].latestMessage = error.localizedDescription
        }
        log(action, detail: error.localizedDescription, symbol: "exclamationmark.triangle.fill")
    }

    private func simulateProgress(for id: UUID) async {
        for progress in [0.32, 0.58, 0.82] {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            update(id, status: .thinking, progress: progress)
        }
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled else { return }
        update(id, status: .needsInput, progress: 0.92)
        if let agent = agents.first(where: { $0.id == id }) {
            log("Review requested", detail: agent.task, symbol: "person.crop.circle.badge.questionmark")
        }
    }

    private func update(_ id: UUID, status: AgentStatus, progress: Double) {
        guard let index = agents.firstIndex(where: { $0.id == id }) else { return }
        agents[index].status = status
        agents[index].progress = progress
        agents[index].updatedAt = .now
    }

    private func log(_ title: String, detail: String, symbol: String) {
        activity.insert(ActivityEvent(title: title, detail: detail, symbol: symbol), at: 0)
    }

    private static let samples: [AgentSession] = [
        AgentSession(
            name: "Agent 1",
            task: "Build the onboarding flow",
            branch: "codex/onboarding",
            status: .thinking,
            progress: 0.64
        ),
        AgentSession(
            name: "Agent 2",
            task: "Review authentication changes",
            branch: "codex/auth-review",
            status: .needsInput,
            progress: 0.92
        ),
        AgentSession(
            name: "Agent 3",
            task: "Add unit test coverage",
            branch: "codex/unit-tests",
            status: .complete,
            progress: 1
        ),
        AgentSession(
            name: "Agent 4",
            task: "Waiting for a task",
            branch: "main",
            status: .idle,
            progress: 0
        )
    ]
}
