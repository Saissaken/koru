import BrowserCore
import SwiftUI

/// A quiet line above the profiles while an agent works or is paused, with Follow and Stop.
/// Hidden otherwise, so the sidebar stays clean.
struct AgentStatusBar: View {
    let model: BrowserModel
    /// When the line was last brought up to date. Refreshed when an agent acts and once more when
    /// its working window ends, instead of a timer that wakes the app every few seconds.
    @State private var now = Date()

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0)
            line(model.agent, working: model.agent.isWorking(now: max(now, model.agent.lastCommandAt ?? now)))
        }
        .task(id: model.agent.lastCommandAt) {
            now = Date()
            guard let last = model.agent.lastCommandAt else { return }
            let remaining = last.addingTimeInterval(AgentActivity.workingWindow).timeIntervalSinceNow
            guard remaining > 0 else { return }
            try? await Task.sleep(for: .seconds(remaining), tolerance: .seconds(1))
            now = Date()
        }
    }

    @ViewBuilder
    private func line(_ agent: AgentActivity, working: Bool) -> some View {
        if agent.isPaused || working || agent.isFollowing {
            HStack(spacing: 6) {
                Image(systemName: agent.isPaused ? "pause.circle" : "sparkles")
                    .symbolEffect(.pulse, isActive: working)
                    .foregroundStyle(agent.isPaused ? Color.secondary : Color.accentColor)
                Text(title(agent))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if agent.isPaused {
                    Button("Resume") { model.resumeAgents() }
                } else {
                    Button(agent.isFollowing ? String(localized: "Unfollow") : String(localized: "Follow")) { model.toggleFollowAgent() }
                        .help("Show what the agent does, live")
                    Button("Stop") { model.stopAgents() }
                        .help("Pause the agent until you resume it")
                }
            }
            .buttonStyle(.borderless)
            .font(.system(size: 12))
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.primary.opacity(0.06)))
            .transition(.opacity)
        }
    }

    private func title(_ agent: AgentActivity) -> String {
        let name = agent.client ?? String(localized: "Agent")
        if agent.isPaused { return String(localized: "Agents paused") }
        return String(localized: "\(name) is working")
    }
}
