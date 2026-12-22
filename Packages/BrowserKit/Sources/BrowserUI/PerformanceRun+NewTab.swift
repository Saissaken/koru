#if DEBUG
import BrowserCore
import CoreFoundation
import FeatureKit
import Foundation
import WebEngine

/// Opening a page in a new tab, from ⌘T and from the `tabs.open` command, and where its time goes
/// (docs/PERFORMANCE.md). After each flow the log says, as `new tab parts`: the medians of the
/// page's own phases (Navigation Timing) and the longest main thread wait, then the totals of
/// Koru's main thread parts (`FlowTrace.newTab`, signposts in category NewTab) and of the run
/// loop's update, layout, display and commit. Only logged, never compared.
extension PerformanceRun {
    /// ⌘T, an address and Enter, until the page has loaded.
    static func measureOpenURL(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        let parts = NewTabParts()
        defer { parts.stop() }
        var opened: [Double] = []
        for i in 20..<30 {
            opened.append(try await parts.time("commandBar.openURL", model) {
                model.newTab()
                await settle()
                let typed = site.url(i).absoluteString
                guard let firstSuggestion = model.suggestions(for: typed).first else { throw Failure("no suggestion for \(typed)") }
                model.perform(firstSuggestion)
                try await waitForPage(model, title: LocalSite.title(i))
            })
        }
        recorder.record("app.commandBar.openURL.toLoaded", opened)
        parts.log()
    }

    /// New tab with a page, then the same with every feature off, with each feature off in turn,
    /// and with the sidebar hidden.
    /// The differences say what features and the sidebar add to every new tab (docs/PERFORMANCE.md).
    static func measureNewTabCost(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        try await openAndClose("app.tab.new.toLoaded", model, site, from: 300, recorder)

        let variants = featureVariants(model)
        for (index, variant) in variants.enumerated() where !variant.suffix.isEmpty {
            model.session.install(variant.features)
            try await openAndClose("app.tab.new.toLoaded\(variant.suffix)", model, site, from: 400 + index * 10, recorder)
        }
        model.session.install(variants[0].features)

        model.settings.isSidebarVisible = false
        await settle()
        try await openAndClose("app.tab.new.toLoaded.sidebarHidden", model, site, from: 340, recorder)
        model.settings.isSidebarVisible = true
        await settle()
    }

    /// Ten new tabs, each timed until its page loads, closed again so later flows see the same tabs.
    private static func openAndClose(_ metric: String, _ model: BrowserModel, _ site: LocalSite, from first: Int, _ recorder: Recorder) async throws {
        let parts = NewTabParts()
        defer { parts.stop() }
        var samples: [Double] = []
        var opened: [Tab.ID] = []
        for number in first..<first + 10 {
            samples.append(try await parts.time("tab.new", model) { try await openTab(model, site, number) })
            if let id = model.tabs.selectedID { opened.append(id) }
        }
        recorder.record(metric, samples)
        parts.log()
        for id in opened { model.close(id) }
        await settle()
    }

    /// Where the new tabs of one flow spent their time, while it records.
    @MainActor
    final class NewTabParts {
        private struct PagePhases {
            var beforeNavigation: Double
            var pageLoad: Double
            var afterLoad: Double
        }

        private var pages: [PagePhases] = []
        private var longestWaits: [Double] = []
        private var samples: [Double] = []
        private var observers: [CFRunLoopObserver] = []
        private var turnStarted: ContinuousClock.Instant?
        private var isSampling = false

        /// Starts recording Koru's parts, and times the run loop's work before it sleeps: SwiftUI
        /// and AppKit updates, layout, display and the commit to the window server, from the first
        /// observer of that moment to the last.
        init() {
            FlowTrace.newTab.startRecording()
            let begin = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, CFIndex.min) { @Sendable [weak self] _, _ in
                guard let self else { return }
                MainActor.assumeIsolated { self.beginTurn() }
            }
            let end = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, CFIndex.max) { @Sendable [weak self] _, _ in
                guard let self else { return }
                MainActor.assumeIsolated { self.endTurn() }
            }
            observers = [begin, end].compactMap { $0 }
            for observer in observers { CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes) }
        }

        private func beginTurn() { turnStarted = ContinuousClock.now }

        private func endTurn() {
            defer { turnStarted = nil }
            guard isSampling, let turnStarted else { return }
            FlowTrace.newTab.add("run loop update, layout, display, commit", ContinuousClock.now - turnStarted)
        }

        func stop() {
            for observer in observers { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
            observers = []
            FlowTrace.newTab.stopRecording()
        }

        /// Times one new tab until its page has loaded, then reads the page's own phases.
        func time(_ name: StaticString, _ model: BrowserModel, _ body: () async throws -> Void) async throws -> Double {
            let started = Date().timeIntervalSince1970 * 1000
            PerformanceRun.longestPoll = .zero
            isSampling = true
            let total = try await PerformanceRun.time(name, body)
            isSampling = false
            longestWaits.append(PerformanceRun.longestPoll.milliseconds)
            samples.append(total)
            if let timing = try await PerformanceRun.navigationTiming(model) {
                let before = timing[0] - started
                pages.append(PagePhases(beforeNavigation: before, pageLoad: timing[4], afterLoad: total - before - timing[4]))
            }
            return total
        }

        func log() {
            func median(_ values: [Double]) -> String {
                values.isEmpty ? "none" : PerformanceComparison.format(PerformanceMetric(name: "", unit: .milliseconds, values: values).median)
            }
            func format(_ value: Double) -> String { PerformanceComparison.format(value) }
            SmokeTest.say("    new tab parts, medians ms: before navigation \(median(pages.map { $0.beforeNavigation })), "
                + "page load \(median(pages.map { $0.pageLoad })), after load \(median(pages.map { $0.afterLoad })), "
                + "longest main thread wait \(median(longestWaits))")
            // In order, to tell a slow first tab from tabs slow at random.
            SmokeTest.say("    new tab samples ms, in order: " + samples.map(format).joined(separator: ", ")
                + "; before navigation: " + pages.map { format($0.beforeNavigation) }.joined(separator: ", ")
                + "; longest main thread wait: " + longestWaits.map(format).joined(separator: ", "))
            let koru = FlowTrace.newTab.recorded().map { "\($0.name) \(format($0.milliseconds)) (\($0.count)x, longest \(format($0.longest)))" }
            SmokeTest.say("    new tab parts, totals ms: " + koru.joined(separator: ", "))
        }
    }
}
#endif
