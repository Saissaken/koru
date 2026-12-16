import Foundation
import Testing
@testable import BrowserCore

@Suite struct AgentProfileTests {
    private func twoProfiles() -> (ProfileList, Profile.ID, Profile.ID) {
        var list = ProfileList()
        let personal = list.activeID
        let agents = list.add(Profile(name: "Agents", symbol: Profile.agentSymbol), activate: false)
        return (list, personal, agents)
    }

    @Test func agentsUseTheActiveProfileByDefault() {
        let (list, personal, _) = twoProfiles()
        #expect(list.agentProfileID == nil)
        #expect(list.agentWorkspaceID == personal)
        #expect(!list.agentsWorkApart)
    }

    @Test func agentProfileStaysWhileTheUserSwitches() {
        let (initial, personal, agents) = twoProfiles()
        var list = initial
        list.setAgentProfile(agents)
        #expect(list.agentWorkspaceID == agents && list.agentsWorkApart)
        list.activate(agents)
        #expect(list.agentWorkspaceID == agents && !list.agentsWorkApart)
        list.activate(personal)
        #expect(list.agentWorkspaceID == agents)
    }

    @Test func unknownProfileMeansActive() {
        let (initial, personal, _) = twoProfiles()
        var list = initial
        list.setAgentProfile(UUID())
        #expect(list.agentProfileID == nil && list.agentWorkspaceID == personal)
    }

    @Test func removingTheAgentProfileFallsBackToActive() {
        let (initial, personal, agents) = twoProfiles()
        var list = initial
        list.setAgentProfile(agents)
        list.remove(agents)
        #expect(list.agentProfileID == nil && list.agentWorkspaceID == personal)
    }

    @Test func agentProfileSurvivesSaving() throws {
        let (initial, _, agents) = twoProfiles()
        var list = initial
        list.setAgentProfile(agents)
        let decoded = try JSONDecoder().decode(ProfileList.self, from: JSONEncoder().encode(list))
        #expect(decoded.agentProfileID == agents)
        #expect(decoded == list)
    }

    @Test func olderFilesHaveNoAgentProfile() throws {
        let id = UUID()
        let json = #"{"profiles":[{"id":"\#(id.uuidString)","name":"Personal","symbol":"house"}],"activeID":"\#(id.uuidString)"}"#
        let list = try JSONDecoder().decode(ProfileList.self, from: Data(json.utf8))
        #expect(list.agentProfileID == nil && list.agentWorkspaceID == id)
    }

    @Test func savedAgentProfileThatNoLongerExistsIsDropped() throws {
        let id = UUID()
        let json = #"{"profiles":[{"id":"\#(id.uuidString)","name":"Personal","symbol":"house"}],"activeID":"\#(id.uuidString)","agentProfileID":"\#(UUID().uuidString)"}"#
        let list = try JSONDecoder().decode(ProfileList.self, from: Data(json.utf8))
        #expect(list.agentProfileID == nil)
    }

    @Test func choiceReadsKeywordsNamesAndIds() {
        let (list, personal, agents) = twoProfiles()
        #expect(AgentProfileChoice("active", in: list) == .active)
        #expect(AgentProfileChoice("NEW", in: list) == .new)
        #expect(AgentProfileChoice("agents", in: list) == .profile(agents))
        #expect(AgentProfileChoice(personal.uuidString, in: list) == .profile(personal))
        #expect(AgentProfileChoice(personal.uuidString.lowercased(), in: list) == .profile(personal))
        #expect(AgentProfileChoice("nobody", in: list) == nil)
        #expect(AgentProfileChoice(AgentProfileChoice.profile(agents).argument, in: list) == .profile(agents))
    }

    @Test func agentProfileNameAvoidsTakenNames() {
        var list = ProfileList()
        #expect(list.suggestedAgentProfileName() == "Agents")
        list.add(Profile(name: "Agents"))
        #expect(list.suggestedAgentProfileName() == "Agents 2")
        list.add(Profile(name: "Agents 2"))
        #expect(list.suggestedAgentProfileName() == "Agents 3")
    }
}
