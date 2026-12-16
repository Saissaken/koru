import Foundation
import Testing
@testable import BrowserCore

@Suite struct ConsoleLogTests {
    @Test func keepsTheNewestLines() {
        var log = ConsoleLog()
        for index in 0..<(ConsoleLog.capacity + 5) { log.append(ConsoleEntry(level: .log, message: "\(index)")) }
        #expect(log.entries.count == ConsoleLog.capacity)
        #expect(log.entries.first?.message == "5")
        #expect(log.dropped == 5)
        #expect(log.recent(2).map(\.message) == ["\(ConsoleLog.capacity + 3)", "\(ConsoleLog.capacity + 4)"])
        log.clear()
        #expect(log.entries.isEmpty && log.dropped == 0)
    }

    @Test func filtersByLevel() {
        var log = ConsoleLog()
        log.append(ConsoleEntry(level: .debug, message: "d"))
        log.append(ConsoleEntry(level: .log, message: "l"))
        log.append(ConsoleEntry(level: .warn, message: "w"))
        log.append(ConsoleEntry(level: .error, message: "e", source: "app.js", line: 3))
        #expect(log.recent(10, minimum: .warn).map(\.message) == ["w", "e"])
        #expect(log.recent(10, minimum: .error).map(\.message) == ["e"])
        #expect(log.recent(10).count == 4)
    }

    @Test func cutsLongMessages() {
        let entry = ConsoleEntry(level: .log, message: String(repeating: "x", count: 10_000))
        #expect(entry.message.count == ConsoleLog.maxMessageLength)
    }

    @Test func developerCommands() throws {
        let console = try #require(CommandCatalog.builtIn.first { $0.id == .pageConsole })
        #expect(console.availableToAgents, "agents read the console of their own tab")
        #expect(console.showsInCommandBar == false)
        for id in [CommandID.devShowConsole, .devEmptyCaches] {
            let command = try #require(CommandCatalog.builtIn.first { $0.id == id })
            #expect(command.availableToAgents == false)
        }
    }
}
