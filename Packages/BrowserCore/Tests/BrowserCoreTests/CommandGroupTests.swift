import Foundation
import Testing
@testable import BrowserCore

@Suite struct CommandGroupTests {
    @Test func idsAreUniqueAcrossGroups() {
        let ids = CommandCatalog.builtInCore.map(\.id) + CommandGroup.all.flatMap { $0.commands.map(\.id) }
        var seen = Set<CommandID>()
        let repeated = ids.filter { !seen.insert($0).inserted }
        #expect(repeated.isEmpty, "Declared twice: \(repeated.map(\.rawValue))")
    }

    @Test func groupsAreSortedAndNamedOnce() {
        let names = CommandGroup.all.map(\.name)
        #expect(names == names.sorted(), "Keep CommandGroup.all sorted by name.")
        #expect(Set(names).count == names.count)
        #expect(CommandGroup.all.allSatisfy { !$0.name.isEmpty && !$0.commands.isEmpty })
    }

    @Test func builtInHasEveryGroup() {
        let ids = Set(CommandCatalog.builtIn.map(\.id))
        let grouped = CommandGroup.all.flatMap { $0.commands.map(\.id) }
        #expect(grouped.allSatisfy { ids.contains($0) })
        #expect(CommandCatalog.builtIn.count == CommandCatalog.builtInCore.count + grouped.count)
    }

    @Test func catalogKeepsGroupCommands() {
        let group = CommandGroup("example", [CommandDescriptor("example.run", title: "Run Example", summary: "Runs the example.")])
        let catalog = CommandCatalog(CommandCatalog.builtInCore + group.commands)
        #expect(catalog.descriptor("example.run")?.title == "Run Example")
    }
}
