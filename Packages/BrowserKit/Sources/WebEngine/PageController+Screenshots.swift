import AppKit
import BrowserCore
import WebKit

extension PageController {
    public struct Screenshot: Sendable {
        public var data: Data
        public var width: Int
        public var height: Int
    }

    struct LentWindow {
        let window: NSWindow
        let frame: CGRect
    }

    /// The window lent to a tab that isn't on screen. Nobody sees it, so nothing may wait in it
    /// for a person: no dialog, no sheet.
    final class BorrowedWindow: NSWindow {}

    /// Whether a person can see the page: it is in one of Koru's windows, not a borrowed one.
    var isOnScreen: Bool {
        guard let window = webView.window else { return false }
        return !(window is BorrowedWindow)
    }

    /// A tab that isn't on screen has no window. Lends it one that is never shown, so it can draw
    /// and take events. Nil when the tab has a window of its own.
    func lendWindow() -> LentWindow? {
        guard webView.window == nil else { return nil }
        let frame = webView.frame
        let window = BorrowedWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: frame.width, height: frame.height),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        window.ignoresMouseEvents = true
        window.contentView?.addSubview(webView)
        webView.frame = window.contentView?.bounds ?? frame
        return LentWindow(window: window, frame: frame)
    }

    /// Takes the lent window back, unless the tab was put on screen meanwhile.
    func giveBack(_ lent: LentWindow?) {
        guard let lent else { return }
        if webView.window === lent.window {
            webView.removeFromSuperview()
            webView.frame = lent.frame
        }
        lent.window.close()
    }

    /// A JPEG of what the tab shows, at most `maxWidth` points wide, at 1x so it stays small.
    /// Works for tabs in the background: a tab that isn't on screen is lent a window that is
    /// never shown, just for the picture.
    public func screenshotJPEG(maxWidth: CGFloat = 1280, quality: Double = 0.75) async throws -> Screenshot {
        // WebKit doesn't draw a page that waits for a dialog; say why instead of timing out.
        if let agentDialog { throw CommandError.unavailable(agentDialog.blockingReason) }
        let configuration = WKSnapshotConfiguration()
        if webView.bounds.width > maxWidth { configuration.snapshotWidth = NSNumber(value: Double(maxWidth)) }
        let lent = await lendWindowIfNeeded()
        defer { giveBack(lent) }
        // A view that isn't on screen may never get the screen update a snapshot waits for, so the
        // first try can time out. Then take what WebKit already drew instead of waiting.
        do {
            return try await snapshot(configuration, quality: quality, timeout: .seconds(5))
        } catch AgentError.timedOut {
            configuration.afterScreenUpdates = false
            return try await snapshot(configuration, quality: quality, timeout: .seconds(5))
        }
    }

    private func snapshot(_ configuration: WKSnapshotConfiguration, quality: Double, timeout: Duration) async throws -> Screenshot {
        let once = Once<Screenshot>(timeout: timeout, AgentError.timedOut)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Screenshot, any Error>) in
            once.start(continuation)
            webView.takeSnapshot(with: configuration) { image, error in
                MainActor.assumeIsolated {
                    if let image, let shot = Self.jpeg(image, quality: quality) {
                        once.finish(.success(shot))
                    } else {
                        once.finish(.failure(error ?? AgentError.emptyPage))
                    }
                }
            }
        }
    }

    /// `lendWindow()`, then a moment for WebKit to draw in the lent window.
    private func lendWindowIfNeeded() async -> LentWindow? {
        let lent = lendWindow()
        if lent != nil { try? await Task.sleep(for: .milliseconds(200)) }
        return lent
    }

    // MARK: Screenshots to the clipboard

    /// The box of an element, found by `ScreenshotElement.script` with the given input.
    public func elementBox(input: String) async throws -> ScreenshotElement.Box {
        try ScreenshotElement.box(from: try await runAgentScript(ScreenshotElement.script, input: input, timeout: .seconds(5)))
    }

    /// A PNG of part of what the tab shows, at the screen's resolution. `rect` is in points of the
    /// web view, top left origin; nil means everything on screen.
    public func snapshotPNG(of rect: CGRect? = nil) async throws -> Screenshot {
        let configuration = WKSnapshotConfiguration()
        if let rect { configuration.rect = rect }
        let lent = await lendWindowIfNeeded()
        defer { giveBack(lent) }
        // As in `screenshotJPEG`: a view that isn't on screen may never get the update a snapshot
        // waits for, so after a short wait take what WebKit already drew.
        do {
            return try await snapshotPNG(configuration, timeout: .seconds(3))
        } catch AgentError.timedOut {
            configuration.afterScreenUpdates = false
            return try await snapshotPNG(configuration, timeout: .seconds(5))
        }
    }

    private func snapshotPNG(_ configuration: WKSnapshotConfiguration, timeout: Duration) async throws -> Screenshot {
        let once = Once<Screenshot>(timeout: timeout, AgentError.timedOut)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Screenshot, any Error>) in
            once.start(continuation)
            webView.takeSnapshot(with: configuration) { image, error in
                MainActor.assumeIsolated {
                    if let image, let shot = Self.png(image) {
                        once.finish(.success(shot))
                    } else {
                        once.finish(.failure(error ?? AgentError.emptyPage))
                    }
                }
            }
        }
    }

    /// Draws full-page screenshots' PDFs outside the app (`IconDecoder`).
    private static let pdfRenderer = IconDecoderClient()

    /// A PNG of the whole scrolling page. WebKit makes a PDF of the full page, as it looks on
    /// screen, which is then drawn into a bitmap at the screen's scale (less for very long pages).
    public func fullPagePNG() async throws -> Screenshot {
        let scale = Double(webView.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        let lent = await lendWindowIfNeeded()
        defer { giveBack(lent) }
        let once = Once<Data>(timeout: .seconds(30), AgentError.timedOut)
        let pdf = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
            once.start(continuation)
            webView.createPDF(configuration: WKPDFConfiguration()) { result in
                MainActor.assumeIsolated { once.finish(result) }
            }
        }
        // WebKit makes the PDF in the page's process, which a page can take over: it's drawn by the
        // sandboxed IconDecoder service, not in the app.
        guard let shot = await Self.pdfRenderer.renderPDF(pdf, preferredScale: scale) else { throw AgentError.emptyPage }
        return Screenshot(data: shot.png, width: shot.width, height: shot.height)
    }

    private static func png(_ image: NSImage) -> Screenshot? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let data = rep.representation(using: .png, properties: [:]) else { return nil }
        return Screenshot(data: data, width: cgImage.width, height: cgImage.height)
    }

    private static func jpeg(_ image: NSImage, quality: Double) -> Screenshot? {
        let width = Int(image.size.width.rounded()), height = Int(image.size.height.rounded())
        guard width > 0, height > 0, let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: image.size).fill()
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using: .jpeg, properties: [.compressionFactor: quality]) else { return nil }
        return Screenshot(data: data, width: width, height: height)
    }
}
