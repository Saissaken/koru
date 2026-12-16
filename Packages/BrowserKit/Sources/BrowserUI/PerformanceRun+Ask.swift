#if DEBUG
import BrowserCore
import FeatureKit
import Foundation

/// How well and how fast Apple's on-device model turns sentences into commands, in English and
/// Spanish, against a fixed set of tabs. Skipped where Apple Intelligence isn't available, as on
/// CI runners; run `-Benchmark YES` on a Mac that has it to measure.
extension PerformanceRun {
    private struct AskCase {
        var request: String
        /// Command ids, with `@tab` for steps on a named tab; empty when nothing should run.
        var expected: [String]
    }

    private static let askTabs: [(key: String, tab: Tab)] = [
        ("yt1", Tab(url: URL(string: "https://www.youtube.com/watch?v=1"), title: "Lo-fi beats to study to - YouTube", lastActiveAt: Date(timeIntervalSince1970: 10))),
        ("gh", Tab(url: URL(string: "https://github.com/apple/swift"), title: "apple/swift: The Swift Programming Language", lastActiveAt: Date(timeIntervalSince1970: 60))),
        ("mail", Tab(url: URL(string: "https://mail.google.com/mail/u/0"), title: "Inbox (3) - Gmail", lastActiveAt: Date(timeIntervalSince1970: 20))),
        ("yt2", Tab(url: URL(string: "https://www.youtube.com/watch?v=2"), title: "WWDC keynote - YouTube", lastActiveAt: Date(timeIntervalSince1970: 30))),
        ("docs", Tab(url: URL(string: "https://developer.apple.com/documentation/swift"), title: "Swift | Apple Developer Documentation", lastActiveAt: Date(timeIntervalSince1970: 40))),
        ("news", Tab(url: URL(string: "https://www.lanacion.com.ar/economia"), title: "Economía - LA NACION", lastActiveAt: Date(timeIntervalSince1970: 50))),
    ]

    private static let askCases: [AskCase] = [
        AskCase(request: "close all youtube tabs", expected: ["tabs.close@yt1", "tabs.close@yt2"]),
        AskCase(request: "cierra las pestañas de YouTube", expected: ["tabs.close@yt1", "tabs.close@yt2"]),  // english-check: ignore
        AskCase(request: "close this tab please", expected: ["tabs.close"]),
        AskCase(request: "cierra esta pestaña", expected: ["tabs.close"]),  // english-check: ignore
        AskCase(request: "go to my gmail inbox", expected: ["tabs.select@mail"]),
        AskCase(request: "andá a la documentación de swift", expected: ["tabs.select@docs"]),
        AskCase(request: "reload the page", expected: ["page.reload"]),
        AskCase(request: "recarga la página", expected: ["page.reload"]),  // english-check: ignore
        AskCase(request: "clear my browsing history", expected: ["history.clear"]),
        AskCase(request: "borra todo el historial", expected: ["history.clear"]),
        AskCase(request: "make the page bigger", expected: ["page.zoomIn"]),
        AskCase(request: "reopen the tab I just closed", expected: ["tabs.reopen"]),
        AskCase(request: "vuelve a abrir la pestaña que cerré", expected: ["tabs.reopen"]),  // english-check: ignore
        AskCase(request: "hide the sidebar for now", expected: ["sidebar.toggle"]),
        AskCase(request: "book a flight to Paris", expected: []),
    ]

    /// `app.ask.planMiss`: requests whose plan differs from the expected one (lower is better).
    /// `app.ask.toPlan`: from Return to a checked plan, per request.
    static func measureAsk(_ model: BrowserModel, _ recorder: Recorder) async {
        guard OnDeviceModel.isAvailable else {
            SmokeTest.say("  app.ask: skipped, \(OnDeviceModel.availability)")
            return
        }
        let tabs = askTabs.map(\.tab)
        let keys = Dictionary(uniqueKeysWithValues: askTabs.map { ($0.tab.id, $0.key) })
        var misses = 0.0
        var latencies: [Double] = []
        for test in askCases {
            let context = CommandAssistant.Context(
                catalog: model.commands, candidates: CommandIntent.candidates(for: test.request, in: model.commands),
                tabs: tabs, current: askTabs[1].tab.id, choices: { _ in [] })
            let clock = ContinuousClock()
            let start = clock.now
            var got: [String]
            do {
                let plan = try await model.assistant.plan(test.request, context: context)
                got = plan.steps.map { step in
                    guard case .string(let id)? = step.invocation.arguments["id"], let uuid = UUID(uuidString: id), let key = keys[uuid] else {
                        return step.invocation.id.rawValue
                    }
                    return "\(step.invocation.id.rawValue)@\(key)"
                }
            } catch {
                got = []
            }
            latencies.append((clock.now - start).milliseconds)
            if got.sorted() != test.expected.sorted() {
                misses += 1
                SmokeTest.say("  app.ask miss: \"\(test.request)\" gave \(got), expected \(test.expected)")
            }
        }
        model.assistant.cancel()
        recorder.record("app.ask.planMiss", [misses], unit: .count)
        recorder.record("app.ask.toPlan", latencies)
    }
}
#endif
