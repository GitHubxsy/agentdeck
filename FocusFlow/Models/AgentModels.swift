import Foundation

enum AgentStatus: String, Codable, CaseIterable, Sendable {
    case idle
    case thinking
    case complete
    case needsInput
    case error

    var title: String {
        switch self {
        case .idle: "Idle"
        case .thinking: "Thinking"
        case .complete: "Complete"
        case .needsInput: "Needs input"
        case .error: "Error"
        }
    }

    var symbol: String {
        switch self {
        case .idle: "circle.dotted"
        case .thinking: "waveform.path.ecg"
        case .complete: "checkmark"
        case .needsInput: "questionmark"
        case .error: "exclamationmark"
        }
    }
}

enum ReasoningDepth: Int, Codable, CaseIterable, Identifiable, Sendable {
    case quick
    case balanced
    case deep
    case maximum

    var id: Self { self }

    var title: String {
        switch self {
        case .quick: "Quick"
        case .balanced: "Balanced"
        case .deep: "Deep"
        case .maximum: "Maximum"
        }
    }

    var detail: String {
        switch self {
        case .quick: "Fast responses"
        case .balanced: "Everyday coding"
        case .deep: "Complex changes"
        case .maximum: "Hardest problems"
        }
    }
}

enum DeckSkill: String, CaseIterable, Identifiable, Sendable {
    case explain
    case test
    case document
    case refactor

    var id: Self { self }

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .explain: "lightbulb.max"
        case .test: "checkmark.diamond"
        case .document: "doc.text"
        case .refactor: "arrow.triangle.2.circlepath"
        }
    }
}

struct AgentSession: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var remoteID: String?
    var name: String
    var task: String
    var branch: String
    var status: AgentStatus
    var progress: Double
    var latestMessage: String?
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        remoteID: String? = nil,
        name: String,
        task: String,
        branch: String,
        status: AgentStatus,
        progress: Double,
        latestMessage: String? = nil,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.remoteID = remoteID
        self.name = name
        self.task = task
        self.branch = branch
        self.status = status
        self.progress = progress
        self.latestMessage = latestMessage
        self.updatedAt = updatedAt
    }
}

struct ActivityEvent: Identifiable, Hashable, Sendable {
    let id = UUID()
    let title: String
    let detail: String
    let symbol: String
    let date: Date

    init(title: String, detail: String, symbol: String, date: Date = .now) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.date = date
    }
}
