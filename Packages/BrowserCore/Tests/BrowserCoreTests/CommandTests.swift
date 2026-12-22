import Foundation
import Testing
@testable import BrowserCore
import AdBlockRules

@Suite struct CommandCatalogTests {
    let catalog = CommandCatalog()

    @Test func idsAreUniqueAndDotted() {
        let ids = CommandCatalog.builtIn.map(\.id.rawValue)
        #expect(Set(ids).count == ids.count)
        #expect(ids.allSatisfy { $0.split(separator: ".").count == 2 })
    }

    @Test func duplicatesAreDropped() {
        let one = CommandDescriptor("a.b", title: "A", summary: "First")
        let two = CommandDescriptor("a.b", title: "B", summary: "Second")
        #expect(CommandCatalog([one, two]).descriptors.map(\.title) == ["A"])
    }

    @Test func validatesArguments() throws {
        #expect(throws: CommandError.unknownCommand("nope.nope")) { try catalog.validate(.init("nope.nope")) }
        #expect(throws: CommandError.missingArgument("text")) { try catalog.validate(.init(.tabsOpen)) }
        #expect(throws: CommandError.wrongType("newTab", expected: .boolean)) {
            try catalog.validate(.init(.tabsOpen, ["text": .string("a"), "newTab": .string("yes")]))
        }
        #expect(throws: CommandError.unexpectedArgument("color")) { try catalog.validate(.init(.pageReload, ["color": .string("red")])) }
        let descriptor = try catalog.validate(.init(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)]))
        #expect(descriptor.id == .tabsOpen)
    }

    @Test func invocationDecodesFromAgentJSON() throws {
        let json = #"{"id":"tabs.open","arguments":{"text":"example.com","newTab":true}}"#
        let invocation = try JSONDecoder().decode(CommandInvocation.self, from: Data(json.utf8))
        #expect(invocation.id == .tabsOpen)
        #expect(invocation.string("text") == "example.com")
        #expect(invocation.boolean("newTab") == true)
        #expect(invocation.integer("text") == nil)

        let minutes = try JSONDecoder().decode([String: CommandValue].self, from: Data(#"{"minutes":15}"#.utf8))
        #expect(minutes["minutes"] == .integer(15))
    }

    @Test func schemaDescribesArguments() throws {
        let schema = ArgumentSchema(try #require(catalog.descriptor(.tabsOpen)))
        #expect(schema.required == ["text"])
        #expect(schema.properties["newTab"]?.type == "boolean")
        let json = String(decoding: try JSONEncoder().encode(schema), as: UTF8.self)
        #expect(json.contains(#""additionalProperties":false"#))
    }

    @Test func entriesExpandChoicesAndSkipAgentOnlyCommands() {
        let entries = catalog.entries { descriptor in
            descriptor.id == .profilesSwitch
                ? [CommandChoice(.string("1"), title: "Personal"), CommandChoice(.string("2"), title: "Work")]
                : []
        }
        let ids = entries.map(\.invocation.id)
        #expect(!ids.contains(.tabsList))
        #expect(!ids.contains(.settingsSearchEngine)) // No choices offered.
        #expect(ids.contains(.pageReload))
        #expect(ids.contains(.tabsClose)) // Only optional arguments: one plain entry.
        let switches = entries.filter { $0.invocation.id == .profilesSwitch }
        #expect(switches.map(\.choiceTitle) == ["Personal", "Work"])
        #expect(switches[1].invocation.string("profile") == "2")
        #expect(Set(entries.map(\.id)).count == entries.count)
    }

    @Test func resultEncodesJSON() throws {
        let result = try CommandResult.json(["b": 2, "a": 1])
        #expect(result.text.contains("\"a\" : 1"))
        #expect(result.text.firstRange(of: "\"a\"")!.lowerBound < result.text.firstRange(of: "\"b\"")!.lowerBound)
    }
}

@Suite struct CommandBarCommandTests {
    let catalog = CommandCatalog()
    var entries: [CommandEntry] {
        catalog.entries { descriptor in
            descriptor.id == .profilesSwitch ? [CommandChoice(.string("w"), title: "Work")] : []
        }
    }

    @Test func commandsAreHiddenWhenEmpty() {
        let results = CommandBarSearch.suggestions(for: "", tabs: [], commands: entries)
        #expect(results.isEmpty)
    }

    @Test func typedCommandComesBeforeSearch() {
        let results = CommandBarSearch.suggestions(for: "reload", tabs: [], commands: entries)
        guard case .command(let entry)? = results.first else { Issue.record("expected a command first"); return }
        #expect(entry.invocation.id == .pageReload)
        #expect(results.contains(.search("reload")))
    }

    @Test func keywordsFindCommands() {
        let results = CommandBarSearch.suggestions(for: "refresh", tabs: [], commands: entries)
        #expect(results.contains { if case .command(let e) = $0 { e.invocation.id == .pageReload } else { false } })
        #expect(results.first == .search("refresh"))
    }

    @Test func choiceNameFindsCommand() {
        let results = CommandBarSearch.suggestions(for: "work", tabs: [], commands: entries)
        guard case .command(let entry)? = results.first else { Issue.record("expected a command first"); return }
        #expect(entry.invocation == CommandInvocation(.profilesSwitch, ["profile": .string("w")]))
    }

    @Test func oneLetterOnlyMatchesTitleStart() {
        let results = CommandBarSearch.suggestions(for: "z", tabs: [], commands: entries)
        let commandIDs = results.compactMap { if case .command(let e) = $0 { e.invocation.id } else { nil } }
        #expect(Set(commandIDs) == [.pageZoomIn, .pageZoomOut])
    }

    @Test func strongTabStillBeatsCommand() {
        let tab = Tab(url: URL(string: "https://reload.example"), title: "Reload Magazine")
        let results = CommandBarSearch.suggestions(for: "reload", tabs: [tab], commands: entries)
        #expect(results.first?.id == "tab:\(tab.id.uuidString)")
    }
}

@Suite struct CommandDocsTests {
    /// docs/COMMANDS.md and the files in docs/commands/ are the reference for agents and people;
    /// together they must list every command.
    @Test func everyCommandIsDocumented() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let folder = repo.appendingPathComponent("docs/commands")
        let groups = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let files = [repo.appendingPathComponent("docs/COMMANDS.md")] + groups.filter { $0.pathExtension == "md" }
        let docs = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
        let missing = (CommandCatalog.builtIn + AdBlockCommands.descriptors).map(\.id.rawValue).filter { !docs.contains("| `\($0)` |") }
        #expect(missing.isEmpty, "Add these to docs/commands/<area>.md: \(missing)")
    }
}
