import Testing
@testable import BrowserCore

@Suite struct MacIntegrationCommandTests {
    @Test func defaultBrowserAndInspectorAreForPeopleOnly() throws {
        for id in [CommandID.appMakeDefaultBrowser, .pageInspect] {
            let command = try #require(CommandCatalog.builtIn.first { $0.id == id })
            #expect(command.availableToAgents == false, "\(id) changes the Mac or opens a window")
            #expect(command.showsInCommandBar)
            #expect(command.arguments.isEmpty)
        }
    }
}
