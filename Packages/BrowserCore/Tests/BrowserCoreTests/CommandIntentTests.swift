import Foundation
import Testing
@testable import BrowserCore

@Suite struct CommandIntentTests {
    let youtube1 = Tab(url: URL(string: "https://www.youtube.com/watch?v=1"), title: "Lo-fi beats - YouTube", lastActiveAt: Date(timeIntervalSince1970: 10))
    let youtube2 = Tab(url: URL(string: "https://www.youtube.com/watch?v=2"), title: "WWDC keynote - YouTube", lastActiveAt: Date(timeIntervalSince1970: 30))
    let docs = Tab(url: URL(string: "https://developer.apple.com/documentation/swift"), title: "Swift | Apple Developer Documentation", lastActiveAt: Date(timeIntervalSince1970: 20))
    let news = Tab(url: URL(string: "https://www.lanacion.com.ar/economia"), title: "Economía - LA NACION", lastActiveAt: Date(timeIntervalSince1970: 40))
    var tabs: [Tab] { [youtube1, docs, youtube2, news] }
    let catalog = CommandCatalog()
    var offered: Set<CommandID> { Set(catalog.descriptors.filter(CommandIntent.isOffered).map(\.id)) }

    // MARK: When to offer it

    @Test func ordersComeFirst() {
        #expect(CommandIntent.placement(for: "close all YouTube tabs") == .top)
        #expect(CommandIntent.placement(for: "cierra las pestañas de YouTube") == .top)  // english-check: ignore
        #expect(CommandIntent.placement(for: "Abre una pestaña nueva") == .top)  // english-check: ignore
    }

    @Test func otherSentencesComeAfterTheFirstResult() {
        #expect(CommandIntent.placement(for: "best pizza in buenos aires") == .afterFirst)
        #expect(CommandIntent.placement(for: "las tabs de youtube") == .afterFirst)
    }

    @Test func shortTextAddressesAndCommandTitlesAreLeftAlone() {
        #expect(CommandIntent.placement(for: "close tab") == nil)
        #expect(CommandIntent.placement(for: "youtube") == nil)
        #expect(CommandIntent.placement(for: "github.com/apple/swift/issues") == nil)
        #expect(CommandIntent.placement(for: "reopen closed tab", commandTitles: ["Reopen Closed Tab"]) == nil)
    }

    @Test func askRowGoesWherePlacementSays() {
        let search = CommandSuggestion.search("x")
        let top = CommandIntent.insertingAsk("close all youtube tabs", into: [search])
        #expect(top == [.ask("close all youtube tabs"), search])
        let after = CommandIntent.insertingAsk(" pizza near the office ", into: [search, .search("y")])
        #expect(after == [search, .ask("pizza near the office"), .search("y")])
        #expect(CommandIntent.insertingAsk("hi", into: [search]) == [search])
    }

    // MARK: Which commands

    @Test func candidatesFindTheCommandInEnglishAndSpanish() {
        let english = CommandIntent.candidates(for: "clear my browsing history", in: catalog).map(\.id)
        #expect(english.contains(.historyClear))
        let spanish = CommandIntent.candidates(for: "borra el historial", in: catalog).map(\.id)
        #expect(spanish.contains(.historyClear))
        let downloads = CommandIntent.candidates(for: "limpia las descargas", in: catalog).map(\.id)  // english-check: ignore
        #expect(downloads.contains(.downloadsClear))
    }

    @Test func candidatesAlwaysHaveTabCommandsAndStaySmall() {
        let ids = CommandIntent.candidates(for: "do something nice", in: catalog, limit: 12).map(\.id)
        #expect(Array(ids.prefix(3)) == [.tabsClose, .tabsSelect, .tabsNew])
        #expect(CommandIntent.candidates(for: "open close switch page tab settings show", in: catalog, limit: 12).count <= 12)
    }

    @Test func agentAndFileCommandsAreNeverOffered() {
        #expect(!offered.contains(.pageClick))
        #expect(!offered.contains(.pageRead))
        #expect(!offered.contains(.agentsDisconnect))
        #expect(!offered.contains(.profilesExport))
        #expect(!offered.contains(.commandBarAsk))
        #expect(offered.contains(.tabsSelect))
        #expect(offered.contains(.tabsOpen))
    }

    @Test func promptListsCommandsWithoutTabIDs() {
        let close = catalog.descriptor(.tabsClose)!
        let engine = catalog.descriptor(.settingsSearchEngine)!
        let prompt = CommandIntent.prompt(for: " close youtube ", candidates: [close, engine]) { descriptor in
            descriptor.id == .settingsSearchEngine ? [CommandChoice(.string("duckduckgo"), title: "DuckDuckGo")] : []
        }
        #expect(prompt.contains("- tabs.close: Close Tab."))
        #expect(prompt.contains("[tabs]"))
        #expect(!prompt.contains("id (string)"))
        #expect(prompt.contains("Choices: DuckDuckGo"))
        #expect(prompt.hasSuffix("Request: close youtube"))
    }

    // MARK: Turning the answer into commands

    @Test func closeEveryYouTubeTab() throws {
        let draft = CommandPlanDraft(steps: [.init(command: "tabs.close", tabs: "youtube")], summary: "Close 2 YouTube tabs")
        let plan = try CommandPlan.make(from: draft, request: "close all youtube tabs", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: news.id)
        #expect(plan.steps.map(\.invocation) == [youtube1, youtube2].map { CommandInvocation(.tabsClose, ["id": .string($0.id.uuidString)]) })
        #expect(plan.steps.map(\.tab) == [youtube1, youtube2])
        #expect(plan.needsPreview)
        #expect(plan.closedTabCount == 2)
        #expect(plan.summary == "Close 2 YouTube tabs")
    }

    @Test func emptyTabWordsMeanTheCurrentTab() throws {
        let draft = CommandPlanDraft(steps: [.init(command: "tabs.close", tabs: "esta pestaña")])  // english-check: ignore
        let plan = try CommandPlan.make(from: draft, request: "cierra esta pestaña", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: docs.id)  // english-check: ignore
        #expect(plan.steps.map(\.invocation) == [CommandInvocation(.tabsClose)])
        #expect(plan.steps.first?.tab == docs)
        #expect(plan.needsPreview, "closing is destructive")
    }

    @Test func switchingPicksTheTabUsedLast() throws {
        let draft = CommandPlanDraft(steps: [.init(command: "tabs.select", tabs: "youtube")])
        let plan = try CommandPlan.make(from: draft, request: "go to youtube", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: news.id)
        #expect(plan.steps.map(\.invocation) == [CommandInvocation(.tabsSelect, ["id": .string(youtube2.id.uuidString)])])
        #expect(!plan.needsPreview, "one safe step runs right away")
    }

    @Test func allMeansEveryTab() throws {
        let draft = CommandPlanDraft(steps: [.init(command: "tabs.close", tabs: "all tabs")])
        let plan = try CommandPlan.make(from: draft, request: "cierra todas las pestañas", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: nil)  // english-check: ignore
        #expect(plan.closedTabCount == 4)
    }

    @Test func noMatchingTabSaysSo() {
        let draft = CommandPlanDraft(steps: [.init(command: "tabs.close", tabs: "netflix")])
        #expect(throws: CommandIntentError.noMatchingTabs("netflix")) {
            try CommandPlan.make(from: draft, request: "close netflix", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: nil)
        }
    }

    @Test func noneAndUnofferedCommandsAreDropped() {
        let draft = CommandPlanDraft(steps: [.init(command: "none"), .init(command: "page.click"), .init(command: "made.up")])
        #expect(throws: CommandIntentError.nothingToDo) {
            try CommandPlan.make(from: draft, request: "book a flight", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: nil)
        }
    }

    @Test func argumentsAreTypedAndChoicesMatchByTitle() throws {
        let draft = CommandPlanDraft(steps: [
            .init(command: "settings.hibernation", arguments: [.init(name: "minutes", value: "30"), .init(name: "bogus", value: "1")]),
            .init(command: "settings.searchEngine", arguments: [.init(name: "engine", value: "duckduckgo")]),
        ])
        let plan = try CommandPlan.make(from: draft, request: "x", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: nil) { descriptor in
            descriptor.id == .settingsSearchEngine ? [CommandChoice(.string("ddg"), title: "DuckDuckGo")] : []
        }
        #expect(plan.steps.map(\.invocation) == [
            CommandInvocation(.settingsHibernation, ["minutes": .integer(30)]),
            CommandInvocation(.settingsSearchEngine, ["engine": .string("ddg")]),
        ])
        #expect(plan.needsPreview, "two steps are shown first")
        #expect(plan.closedTabCount == nil)
    }

    @Test func missingRequiredArgumentIsIncomplete() {
        let draft = CommandPlanDraft(steps: [.init(command: "settings.hibernation")])
        #expect(throws: CommandIntentError.incomplete("Sleep Tabs After")) {
            try CommandPlan.make(from: draft, request: "x", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: nil)
        }
    }

    @Test func modelCannotNameTabIDsItself() throws {
        let draft = CommandPlanDraft(steps: [.init(command: "tabs.close", tabs: "economia", arguments: [.init(name: "id", value: youtube1.id.uuidString)])])
        let plan = try CommandPlan.make(from: draft, request: "x", menu: .init(catalog: catalog, offered: offered), tabs: tabs, current: nil)
        #expect(plan.steps.map(\.tab) == [news])
    }

    @Test func draftDecodesTheModelsJSON() throws {
        let json = #"{"steps":[{"command":"tabs.close","tabs":"youtube","arguments":null},{"command":"page.reload"}],"summary":"Cerrar"}"#  // english-check: ignore
        let draft = try CommandPlanDraft.decode(json: json)
        #expect(draft == CommandPlanDraft(steps: [.init(command: "tabs.close", tabs: "youtube"), .init(command: "page.reload")], summary: "Cerrar"))  // english-check: ignore
    }

    @Test func booleansReadInEitherLanguage() {
        #expect(CommandValue(parsing: "Sí", as: .boolean) == .boolean(true))
        #expect(CommandValue(parsing: "off", as: .boolean) == .boolean(false))
        #expect(CommandValue(parsing: "maybe", as: .boolean) == nil)
        #expect(CommandValue(parsing: "x", as: .integer) == nil)
    }

    @Test func destructiveCommandsAreMarked() {
        for id: CommandID in [.tabsClose, .historyClear, .siteClearData, .downloadsClear, .shortcutsReset, .permissionsReset] {
            #expect(catalog.descriptor(id)?.isDestructive == true, "\(id)")
        }
        #expect(catalog.descriptor(.tabsNew)?.isDestructive == false)
    }

    @Test func descriptorsWithoutTheFlagStillDecode() throws {
        let json = #"{"id":"x.y","title":"X","summary":"Y","keywords":[],"arguments":[],"symbol":"command","showsInCommandBar":true,"availableToAgents":true}"#
        let descriptor = try JSONDecoder().decode(CommandDescriptor.self, from: Data(json.utf8))
        #expect(!descriptor.isDestructive)
    }

    @Test func tabQueryNeedsEveryWord() {
        #expect(TabQuery.matches("swift docs", in: tabs).isEmpty)
        #expect(TabQuery.matches("swift apple", in: tabs) == [docs])
        #expect(TabQuery.matches("las de youtube", in: tabs) == [youtube1, youtube2])
        #expect(TabQuery.meansCurrentTab(""))
        #expect(TabQuery.meansCurrentTab("this tab"))
        #expect(!TabQuery.meansCurrentTab("youtube"))
    }
}
