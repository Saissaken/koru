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
        let date = max(now, model.agents.activity.lastCommandAt ?? now)
        let shown = model.agents.activity.isPaused || model.agents.activity.isWorking(now: date) || model.agents.activity.isFollowing
        ZStack {
            Color.clear.frame(width: 0, height: 0)
            line(model.agents.activity, now: date)
        }
        .motion(Motion.standard, value: shown)
        .task(id: model.agents.activity.lastCommandAt) {
            now = Date()
            guard let last = model.agents.activity.lastCommandAt else { return }
            let remaining = last.addingTimeInterval(AgentActivity.workingWindow).timeIntervalSinceNow
            guard remaining > 0 else { return }
            try? await Task.sleep(for: .seconds(remaining), tolerance: .seconds(1))
            now = Date()
        }
    }

    @ViewBuilder
    private func line(_ agent: AgentActivity, now: Date) -> some View {
        let working = agent.isWorking(now: now)
        if agent.isPaused || working || agent.isFollowing {
            HStack(spacing: 6) {
                Image(systemName: agent.isPaused ? "pause.circle" : "sparkles")
                    .symbolEffect(.pulse, isActive: working)
                    .foregroundStyle(agent.isPaused ? Color.secondary : Color.accentColor)
                Text(title(agent, now: now))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if agent.isPaused {
                    Button("Resume") { model.resumeAgents() }
                } else {
                    Button(agent.isFollowing ? String(localized: "Unfollow") : String(localized: "Follow")) { model.toggleFollowAgent() }
                        .help("Show what the agent does, live. With several agents, the one that acted last")
                    Button("Pause") { model.stopAgents() }
                        .help("Pause the agent until you resume it")
                }
            }
            .buttonStyle(.borderless)
            .font(.callout)
            .padding(.horizontal, 8)
            .frame(height: 28)
            // The same surface as Restart to Update, which can sit right below it.
            .controlGlass(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), fallback: .primary.opacity(0.06))
            .contrastEdge(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous))
            .transition(.card(from: .bottom))
        }
    }

    private func title(_ agent: AgentActivity, now: Date) -> String {
        if agent.isPaused { return String(localized: "Agents paused") }
        let working = agent.activeAgents(now: now).count
        // Follow shows the agent that acted last.
        if working > 1 { return String(localized: "\(working) agents working") }
        let name = agent.client ?? String(localized: "Agent")
        return String(localized: "\(name) is working")
    }
}
