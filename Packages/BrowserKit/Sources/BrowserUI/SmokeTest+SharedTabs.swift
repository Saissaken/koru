#if DEBUG
import BrowserCore
import Foundation

extension SmokeTest {
    /// Agents see only their own tabs until the user shares one, and lose it when it's unshared.
    static func checkSharedTabs(model: BrowserModel, agent: CommandSource, userTab: UUID) async throws {
        let listed = try await model.run(CommandInvocation(.tabsList), from: agent).text
        try expect(!listed.contains(userTab.uuidString), "agents don't list the user's tabs")
        do {
            try await model.run(CommandInvocation(.pageRead, ["id": .string(userTab.uuidString)]), from: agent)
            try expect(false, "agents can't read a tab the user didn't share")
        } catch is CommandError {
            try expect(true, "agents can't read a tab the user didn't share")
        }
        try await model.run(CommandInvocation(.agentsShareTab, ["id": .string(userTab.uuidString)]))
        _ = try await model.run(CommandInvocation(.pageRead, ["id": .string(userTab.uuidString)]), from: agent)
        try expect(true, "agents can read a tab the user shared")
        try await model.run(CommandInvocation(.agentsUnshareTab, ["id": .string(userTab.uuidString)]))
        try expect(!model.agents.activity.mayUse(userTab), "agents.unshareTab takes it back")
    }
}
#endif
