import BrowserCore
import Foundation
import Testing

/// Commands default to open for agents, so a new command could reach the user's tabs or data
/// without anyone deciding it should (AGT-9 to AGT-13). security/agent-commands.txt is that
/// decision: each command open to agents, its scope and why. This keeps the list and the catalog
/// equal.
@Suite struct CommandAgentScopeTests {
    static let scopes: Set<String> = ["own-tabs", "agent-owned", "agent-profile", "app", "site-setting"]

    struct Line { var command: String; var scope: String; var reason: String }

    static func listed() throws -> [Line] {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: repo.appendingPathComponent("security/agent-commands.txt"), encoding: .utf8)
        return text.split(separator: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { return nil }
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(String.init)
            return Line(command: parts[0], scope: parts.count > 1 ? parts[1] : "",
                        reason: parts.count > 2 ? parts[2].trimmingCharacters(in: .whitespaces) : "")
        }
    }

    static var repo: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Features declare their own commands now (`BrowserFeature.commands`). The check above sees
    /// only those in `CommandCatalog.everyCommand`, so a feature's list missing there would give
    /// agents commands nobody scoped (AGT4-4). Every `commands = X.descriptors` a feature declares
    /// must be in it.
    @Test func everyFeaturesCommandsAreChecked() throws {
        let sources = Self.repo.appendingPathComponent("Packages/BrowserKit/Sources")
        let all = try String(contentsOf: Self.repo.appendingPathComponent("Packages/BrowserCore/Tests/BrowserCoreTests/AllCommands.swift"), encoding: .utf8)
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && !$0.path.contains("/FeatureKit/") } ?? []
        var declared: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.split(separator: "\n") where line.contains("let commands = ") || line.contains("var commands: [CommandDescriptor] {") {
                guard let range = line.range(of: "let commands = ") else {
                    Issue.record("\(file.lastPathComponent) computes its commands; declare them as `let commands = X.descriptors` so agents' scope is checked")
                    continue
                }
                let name = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
                declared.append(name)
                #expect(all.contains(name), "\(file.lastPathComponent) declares \(name), which CommandCatalog.everyCommand (AllCommands.swift) leaves out")
            }
        }
        #expect(declared.count >= 10, "found the features' command lists (\(declared))")
    }

    @Test func everyAgentCommandDeclaresItsScope() throws {
        let lines = try Self.listed()
        let open = Set(CommandCatalog.everyCommand.filter(\.availableToAgents).map(\.id.rawValue))
        let listed = Set(lines.map(\.command))
        let missing = open.subtracting(listed).sorted()
        #expect(missing.isEmpty, """
            Agents can run these, but security/agent-commands.txt doesn't say what they reach: \(missing). \
            Add a line with its scope and why, or mark it availableToAgents: false.
            """)
        let closed = listed.subtracting(open).sorted()
        #expect(closed.isEmpty, "security/agent-commands.txt lists commands agents can't run (user-only or gone): \(closed)")
        #expect(lines.count == listed.count, "security/agent-commands.txt lists a command twice")
        for line in lines {
            #expect(Self.scopes.contains(line.scope), "\(line.command): unknown scope \(line.scope)")
            #expect(!line.reason.isEmpty, "\(line.command): say why it is safe")
        }
    }
}
