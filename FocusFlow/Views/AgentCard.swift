import SwiftUI

struct AgentCard: View {
    let agent: AgentSession
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(agent.name.uppercased())
                    .font(.caption2.weight(.black))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Spacer()
                StatusLamp(status: agent.status)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(statusColor.gradient)
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(.white.opacity(0.3), lineWidth: 1)
                Image(systemName: agent.status.symbol)
                    .font(.system(size: 25, weight: .black))
                    .foregroundStyle(.black.opacity(0.78))
                    .symbolEffect(.pulse, options: .repeating, isActive: agent.status == .thinking)
            }
            .frame(height: 58)
            .shadow(color: statusColor.opacity(0.25), radius: 14)

            Text(agent.task)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 6) {
                ProgressView(value: agent.progress)
                    .tint(statusColor)
                HStack {
                    Text(agent.status.title)
                    Spacer()
                    Text(agent.progress, format: .percent.precision(.fractionLength(0)))
                }
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            }
        }
        .padding(13)
        .background(DeckTheme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isSelected ? DeckTheme.accent : .white.opacity(0.08), lineWidth: isSelected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(agent.name), \(agent.status.title), \(agent.task)")
    }

    private var statusColor: Color {
        switch agent.status {
        case .idle: .gray
        case .thinking: DeckTheme.cyan
        case .complete: .green
        case .needsInput: .orange
        case .error: .red
        }
    }
}

struct StatusLamp: View {
    let status: AgentStatus

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(status.title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(color)
        }
    }

    private var color: Color {
        switch status {
        case .idle: .gray
        case .thinking: DeckTheme.cyan
        case .complete: .green
        case .needsInput: .orange
        case .error: .red
        }
    }
}
