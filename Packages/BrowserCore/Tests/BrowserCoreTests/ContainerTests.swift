import Foundation
import Testing
@testable import BrowserCore

@Suite struct ContainerTests {
    @Test func blankOrNewMakesAFreshContainer() {
        var list = ContainerList()
        let first = list.resolve(nil)
        let second = list.resolve("new")
        #expect(first.isNew && second.isNew)
        #expect(first.container.name == "Container 1")
        #expect(second.container.name == "Container 2")
        #expect(first.container.id != second.container.id)
    }

    @Test func existingNameOrIdIsReused() {
        var list = ContainerList()
        let work = list.resolve("Work").container
        #expect(list.resolve("work").container == work)
        #expect(list.resolve(work.id.uuidString).container == work)
        #expect(!list.resolve(" WORK ").isNew)
        #expect(list.containers.count == 1)
    }

    @Test func newContainersGetDifferentColors() {
        var list = ContainerList()
        let colors = (0..<3).map { _ in list.resolve(nil).container.color }
        #expect(Set(colors).count == 3)
        #expect(!colors.contains(nil))
    }

    @Test func suggestedNameSkipsTakenNames() {
        var list = ContainerList()
        _ = list.resolve("Container 1")
        #expect(list.resolve(nil).container.name == "Container 2")
    }

    @Test func removeForgetsTheContainer() {
        var list = ContainerList()
        let work = list.resolve("Work").container
        #expect(list.remove(work.id) == work)
        #expect(list.container(work.id) == nil)
        #expect(list.remove(work.id) == nil)
    }

    @Test func tabsKeepTheirContainerWhenSavedAndDuplicated() throws {
        let container = UUID()
        let tab = Tab(url: URL(string: "https://mail.example.com")!, containerID: container)
        let decoded = try JSONDecoder().decode(Tab.self, from: JSONEncoder().encode(tab))
        #expect(decoded.containerID == container)
        #expect(TabMenu.duplicate(of: tab)?.containerID == container)
    }

    @Test func tabsSavedBeforeContainersLoadWithout() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Mail","lastActiveAt":0}"#
        let tab = try JSONDecoder().decode(Tab.self, from: Data(json.utf8))
        #expect(tab.containerID == nil)
    }

    @Test func unknownColorKeepsTheContainer() throws {
        let json = #"{"containers":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Work","color":"chartreuse"}]}"#
        let list = try JSONDecoder().decode(ContainerList.self, from: Data(json.utf8))
        #expect(list.containers.first?.name == "Work")
        #expect(list.containers.first?.color == nil)
    }
}
