import Foundation
import Testing
@testable import BrowserCore

@Suite struct FeedbackTests {
    let environment = FeedbackEnvironment(appVersion: "33", channel: "nightly", macOS: "26.1")

    private func query(_ url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }

    @Test func bugsOpenTheIssueFormWithVersions() {
        let feedback = Feedback(kind: .bug, title: "Video stutters", details: "On youtube.com & vimeo = 50% speed", environment: environment)
        let url = feedback.url
        #expect(url.absoluteString.hasPrefix("https://github.com/Saissaken/koru/issues/new?"))
        let items = query(url)
        #expect(items["template"] == "bug.yml")
        #expect(items["title"] == "Video stutters")
        #expect(items["what"] == "On youtube.com & vimeo = 50% speed")
        #expect(items["version"] == "Koru 33 (nightly)")
        #expect(items["macos"] == "macOS 26.1")
        #expect(items["screenshot"] == nil)
    }

    @Test func ideasAndOtherGoToDiscussions() {
        let idea = query(Feedback(kind: .idea, details: "Tab groups\nwith colors", environment: environment).url)
        #expect(idea["category"] == "ideas")
        #expect(idea["title"] == "Tab groups")
        #expect(idea["body"]?.hasPrefix("Tab groups\nwith colors") == true)
        #expect(idea["body"]?.contains("Koru 33 (nightly) on macOS 26.1") == true)

        let other = Feedback(kind: .other, details: "Thanks!", environment: environment).url
        #expect(other.absoluteString.hasPrefix("https://github.com/Saissaken/koru/discussions/new?"))
        #expect(query(other)["category"] == "general")
    }

    @Test func aScreenshotAsksToPasteIt() {
        let bug = query(Feedback(kind: .bug, details: "Broken", hasScreenshot: true, environment: environment).url)
        #expect(bug["screenshot"]?.contains("⌘V") == true)
        let idea = query(Feedback(kind: .idea, details: "Look", hasScreenshot: true, environment: environment).url)
        #expect(idea["body"]?.contains("⌘V") == true)
    }

    @Test func plusAndHashSurviveEncoding() {
        let url = Feedback(kind: .bug, details: "C++ #1 a+b", environment: environment).url
        #expect(url.absoluteString.contains("C%2B%2B%20%231%20a%2Bb"))
    }

    @Test func longTitlesAreShortened() {
        let title = Feedback(kind: .idea, details: String(repeating: "word ", count: 40), environment: environment).effectiveTitle
        #expect(title.count == Feedback.maxTitleLength)
        #expect(title.hasSuffix("…"))
    }

    @Test func longTextIsCutToFitAnAddress() {
        for text in [String(repeating: "a", count: 20_000), String(repeating: "ñ€", count: 5_000)] {  // english-check: ignore
            let feedback = Feedback(kind: .bug, title: "Long", details: text, environment: environment)
            let url = feedback.url
            #expect(url.absoluteString.utf8.count <= Feedback.maxURLLength)
            #expect(query(url)["what"]?.hasSuffix("…") == true)
        }
    }

    @Test func emptyFeedbackIsEmpty() {
        #expect(Feedback(kind: .bug, title: " ", details: "\n", environment: environment).isEmpty)
        #expect(!Feedback(kind: .bug, details: "x", environment: environment).isEmpty)
    }

    @Test func macOSVersionsReadNaturally() {
        let short = FeedbackEnvironment(appVersion: "1", channel: "dev", macOS: OperatingSystemVersion(majorVersion: 26, minorVersion: 1, patchVersion: 0))
        #expect(short.macOS == "26.1")
        let long = FeedbackEnvironment(appVersion: "1", channel: "dev", macOS: OperatingSystemVersion(majorVersion: 15, minorVersion: 4, patchVersion: 1))
        #expect(long.macOS == "15.4.1")
    }

    @Test func theCommandIsDeclared() throws {
        let descriptor = try #require(CommandCatalog.builtIn.first { $0.id == .appFeedback })
        #expect(descriptor.showsInCommandBar)
        #expect(descriptor.availableToAgents)
        #expect(descriptor.choiceArgument == nil)
    }
}
