#if DEBUG
import AppKit
import BrowserCore
import Foundation
import QuartzCore
import WebEngine

/// Scrolling a long page (docs/PERFORMANCE.md): the page scrolls 20 points a frame for up to
/// 5,000 points, three times. The page's own frames (`requestAnimationFrame`, where Koru's page
/// scripts run) give `app.scroll.framesDropped` and `app.scroll.hitchTime` (milliseconds of
/// hitches per second); a display link in the app gives `app.scroll.app.framesDropped`, the
/// frames the app's main thread missed meanwhile (`FrameSmoothness`).
extension PerformanceRun {
    static func measureScrolling(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        try await openTab(model, site, 800)
        await settle()
        guard let webView = model.session.selectedPage?.webView else { throw Failure("a page to scroll") }
        var pageDropped: [Double] = []
        var hitchTime: [Double] = []
        var appDropped: [Double] = []
        for _ in 0..<3 {
            let clock = FrameClock(view: webView)
            let value = try await webView.callAsyncJavaScript(scrollScript, arguments: [:], in: nil, contentWorld: .page)
            clock.stop()
            guard let intervals = value as? [Double], intervals.count > 10 else { throw Failure("the page scrolls and reports its frames") }
            let page = FrameSmoothness(intervals: intervals, period: clock.period)
            let app = FrameSmoothness(intervals: clock.intervals, period: clock.period)
            pageDropped.append(Double(page.framesDropped))
            hitchTime.append(page.hitchMillisecondsPerSecond)
            appDropped.append(Double(app.framesDropped))
            SmokeTest.say("    scroll: \(page.frames) page frames, \(app.frames) app frames, refresh \(PerformanceComparison.format(clock.period)) ms")
            await settle()
        }
        recorder.record("app.scroll.framesDropped", pageDropped, unit: .count)
        recorder.record("app.scroll.hitchTime", hitchTime)
        recorder.record("app.scroll.app.framesDropped", appDropped, unit: .count)
        model.close(try selectedTab(model))
        await settle()
    }

    /// Scrolls from the top, one step a frame, and returns the milliseconds between frames. A frame
    /// that never comes (a hidden page) moves on after 100 ms, so the run can't hang.
    private static let scrollScript = """
        const step = 20;
        const end = Math.min(5000, document.documentElement.scrollHeight - innerHeight - 1);
        const frame = () => new Promise((done) => { requestAnimationFrame(done); setTimeout(done, 100); });
        window.scrollTo(0, 0);
        await frame();
        await frame();
        const intervals = [];
        let last = performance.now();
        const start = last;
        while (window.scrollY < end && last - start < 10000) {
            window.scrollBy(0, step);
            await frame();
            const now = performance.now();
            intervals.push(now - last);
            last = now;
        }
        return intervals;
        """

    /// The app's own frames, from a display link on a view: when each refresh reached the main thread.
    @MainActor
    private final class FrameClock: NSObject {
        private var link: CADisplayLink?
        private var last: CFTimeInterval?
        private(set) var intervals: [Double] = []
        /// The display's refresh period in milliseconds, as the link reports it.
        private(set) var period = 1000.0 / 60

        init(view: NSView) {
            super.init()
            let link = view.displayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func tick(_ link: CADisplayLink) {
            if let last { intervals.append((link.timestamp - last) * 1000) }
            last = link.timestamp
            let next = (link.targetTimestamp - link.timestamp) * 1000
            if next > 0 { period = next }
        }

        func stop() {
            link?.invalidate()
            link = nil
        }
    }
}
#endif
