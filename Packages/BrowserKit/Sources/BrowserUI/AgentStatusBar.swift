import BrowserCore
import SwiftUI

/// A quiet line above the profiles while an agent works or is paused, with Follow and Stop.
/// Hidden otherwise, so the sidebar stays clean.
struct AgentStatusBar: View {
    let model: BrowserModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { context in
            let agent = model.agent
            let shown = agent.isPaused || agent.isWorking(now: context.date) || agent.isFollowing
            ZStack {
                if shown {
                    HStack(spacing: 6) {
                        Image(systemName: agent.isPaused ? "pause.circle" : "sparkles")
                            .symbolEffect(.pulse, isActive: agent.isWorking(now: context.date))
                            .foregroundStyle(agent.isPaused ? Color.secondary : Color.accentColor)
                        Text(title(agent, now: context.date))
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
                    .font(.system(size: 12))
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    // The same surface as Restart to Update, which can sit right below it.
                    .controlGlass(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), fallback: .primary.opacity(0.06))
                    .transition(.card(from: .bottom))
                }
            }
            .motion(Motion.standard, value: shown)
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
