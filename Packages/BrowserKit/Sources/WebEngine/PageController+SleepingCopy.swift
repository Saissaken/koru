import BrowserCore
import Foundation
import WebKit

extension PageController {
    /// What a sleeping tab shows when it's opened again (`SleepingCopy`).
    public struct StaticCopy: Sendable {
        public let pdf: Data
        public let url: URL?
        /// How far down the page was scrolled: 0 at the top, 1 at the bottom.
        public let scrollFraction: Double
    }

    /// A PDF of the whole page, as it looks on screen, and where it was scrolled. Nil when the
    /// page doesn't answer in time (stuck in a loop), makes an empty PDF or one over `maxBytes`.
    /// WebKit draws the PDF in the page's own process; this only waits for it.
    public func staticCopy(maxBytes: Int = SleepingCopy.maxBytes, timeout: Duration = .seconds(10)) async -> StaticCopy? {
        let url = webView.url
        let position = await pageValue("return scrollY + ' ' + document.documentElement.scrollHeight", in: .defaultClient, timeout: Self.sleepQuestionTimeout)
        guard position != nil else { return nil }
        // As for a full page screenshot: a tab that isn't on screen is lent a window to draw in.
        let lent = FlowTrace.hibernation.measure("copy lend window") { lendWindow() }
        defer { FlowTrace.hibernation.measure("copy give window back") { giveBack(lent) } }
        if lent != nil { try? await Task.sleep(for: .milliseconds(200)) }
        let pdf = await FlowTrace.hibernation.measureWait("copy PDF") { await self.makePDF(timeout: timeout) }
        guard let pdf, !pdf.isEmpty, pdf.count <= maxBytes else { return nil }
        return StaticCopy(pdf: pdf, url: url, scrollFraction: SleepingCopy.scrollFraction(fromAnswer: position))
    }

    private func makePDF(timeout: Duration) async -> Data? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
            let answer = PageAnswer<Data?>(continuation)
            webView.createPDF(configuration: WKPDFConfiguration()) { result in
                MainActor.assumeIsolated { answer.give(try? result.get()) }
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                answer.give(nil)
            }
        }
    }
}
