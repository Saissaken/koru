import Foundation
import Testing
@testable import BrowserCore

struct PictureInPictureTests {
    @Test func readsTheScriptsAnswers() {
        for outcome in PictureInPicture.Outcome.allCases {
            #expect(PictureInPicture.Outcome(answer: outcome.rawValue) == outcome)
            #expect(!outcome.message.isEmpty)
        }
        #expect(PictureInPicture.Outcome(answer: nil) == .noVideo)
        #expect(PictureInPicture.Outcome(answer: 1) == .noVideo)
        #expect(PictureInPicture.Outcome(answer: "something else") == .noVideo)
    }

    @Test func scriptAnswersOnlyKnownOutcomes() throws {
        let script = PictureInPicture.script
        let answers = script.components(separatedBy: "return '").dropFirst().compactMap { $0.split(separator: "'").first.map(String.init) }
        #expect(Set(answers) == Set(PictureInPicture.Outcome.allCases.map(\.rawValue)))
        // Toggles: the floating window closes before anything else is popped out.
        let close = try #require(script.range(of: "exitPictureInPicture"))
        let open = try #require(script.range(of: "requestPictureInPicture()"))
        #expect(close.lowerBound < open.lowerBound)
        #expect(script.contains("webkitSetPresentationMode('picture-in-picture')"))
    }

    @Test func firstFrameThatActedWins() {
        #expect(PictureInPicture.combine([]) == .noVideo)
        #expect(PictureInPicture.combine([.noVideo, .noVideo]) == .noVideo)
        #expect(PictureInPicture.combine([.noVideo, .refused]) == .refused)
        #expect(PictureInPicture.combine([.refused, .opened]) == .opened)
        #expect(PictureInPicture.combine([.closed, .opened]) == .closed)
    }

    @Test func commandIsForPeopleWithAKey() throws {
        let descriptor = try #require(CommandCatalog().descriptor(.mediaPictureInPicture))
        #expect(descriptor.availableToAgents == false)
        #expect(descriptor.arguments.isEmpty)
        #expect(Shortcuts().chords(for: CommandInvocation(.mediaPictureInPicture)).first == KeyChord(parsing: "ctrl+cmd+p"))
    }
}
