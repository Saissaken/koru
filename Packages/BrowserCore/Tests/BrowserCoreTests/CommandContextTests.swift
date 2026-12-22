import Foundation
import Testing
@testable import BrowserCore

@Suite struct CommandContextTests {
    let mine = UUID()
    let shared = UUID()
    let users = UUID()
    let codex = AgentID("Codex")

    private func activity() -> AgentActivity {
        var activity = AgentActivity()
        activity.record(codex)
        activity.adopt(mine, by: codex)
        activity.share(shared)
        return activity
    }

    private func exists(_ id: UUID) -> Bool { [mine, shared, users].contains(id) }

    @Test func theUserGetsTheSelectedTabOrAnyNamedOne() throws {
        let context = CommandContext.user(selected: users)
        #expect(!context.isAgent)
        #expect(try context.tab(nil, exists: exists) == users)
        #expect(try context.tab(mine.uuidString, exists: exists) == mine)
        #expect(throws: CommandError.unavailable(CommandContext.noTab)) {
            try CommandContext.user(selected: nil).tab(nil, exists: exists)
        }
    }

    @Test func anAgentGetsItsFocusAndOnlyTabsItMayUse() throws {
        let context = CommandContext(agent: codex, activity: activity(), refusal: "That tab is the user's.")
        #expect(context.isAgent)
        #expect(try context.tab(nil, exists: exists) == mine)
        #expect(try context.tab(shared.uuidString, exists: exists) == shared)
        #expect(throws: CommandError.unavailable("That tab is the user's.")) {
            try context.tab(users.uuidString, exists: exists)
        }
    }

    @Test func anAgentMayUseOnlyItsOwnAndSharedTabs() {
        let agent = CommandContext(agent: codex, activity: activity(), refusal: "")
        #expect(agent.mayUse(mine))
        #expect(agent.mayUse(shared))
        #expect(!agent.mayUse(users))
        #expect(CommandContext.user(selected: nil).mayUse(users))
    }

    @Test func anAgentWithoutAnOpenTabIsToldHowToGetOne() {
        let other = CommandContext(agent: AgentID("Claude"), activity: activity(), refusal: "")
        #expect(throws: CommandError.unavailable(CommandContext.noAgentTab)) { try other.tab(nil, exists: exists) }
        // A focused tab that was closed counts as none.
        let closed = CommandContext(agent: codex, activity: activity(), refusal: "")
        #expect(throws: CommandError.unavailable(CommandContext.noAgentTab)) { try closed.tab(nil) { _ in false } }
    }

    @Test func aNamedTabMustExist() {
        let context = CommandContext.user(selected: users)
        #expect(throws: CommandError.invalidValue("tab id", "nope")) { try context.tab("nope", exists: exists) }
        let closed = UUID().uuidString
        #expect(throws: CommandError.invalidValue("tab id", closed)) { try context.tab(closed, exists: exists) }
        #expect(throws: CommandError.invalidValue("tab id", "")) { try context.namedTab(nil, exists: exists) }
    }
}
