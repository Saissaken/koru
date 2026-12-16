#if DEBUG
import BrowserCore
import FeatureKit
import Foundation

extension SmokeTest {
    /// On-device AI: its status, its commands hidden when the Mac can't run the model (CI's can't),
    /// and the card over the page, written into and closed.
    static func checkAssistant(model: BrowserModel) async throws {
        say("On-device AI")
        let status = try JSONDecoder().decode(AssistantStatus.self, from: Data(try await model.run(CommandInvocation(.aiStatus)).text.utf8))
        try expect(!status.availability.isEmpty, "ai.status says whether the model can run (\(status.availability))")
        let offered = Set(model.commandEntries.map(\.invocation.id))
        if status.availability == OnDeviceModel.Availability.available.rawValue {
            try expect(offered.contains(.aiSummarize), "⌘T offers Summarize Page when the model can run")
        } else {
            try expect(!offered.contains(.aiSummarize) && !offered.contains(.aiAsk), "⌘T hides the AI commands when the model can't run")
            var refused = false
            do { _ = try await model.run(CommandInvocation(.aiSummarize)) } catch { refused = true }
            try expect(refused, "ai.summarize says why it can't run instead of failing silently")
        }

        let card = FeatureCard(title: "Summary", subtitle: "example.com", symbol: "sparkles", badge: "On This Mac")
        model.present(card)
        try expect(model.featureCard === card && card.tabID == model.tabs.selectedID, "a card shows over the current tab")
        card.setText("Koru is")
        card.setText("Koru is a browser.")
        try expect(card.phase == .writing && card.arrivals.count == 2, "new words are timed so they fade in")
        card.phase = .done
        model.dismiss(card)
        try expect(model.featureCard == nil, "the card closes")
    }
}
#endif
