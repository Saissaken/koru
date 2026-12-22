import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Screenshots to the clipboard: `screenshot.capture` (⇧⌘2) and `screenshot.copyPage`.
/// Without a mode, the user picks an area or an element on the page (`ScreenshotOverlay`).
extension BrowserModel {
    /// Runs a screenshot command on a tab. `canPick` is false for agents and the command line,
    /// which must say what to capture.
    func runScreenshot(_ invocation: CommandInvocation, in session: ProfileSession, tab id: Tab.ID, canPick: Bool) async throws -> CommandResult {
        let request = try ScreenshotRequest(invocation, canPick: canPick)
        if case .pick(let mode) = request {
            commandBar = nil
            screenshotPicker = mode
            return CommandResult(String(localized: "Drag over an area or click an element. Esc cancels."))
        }
        screenshotPicker = nil
        let page = session.page(for: id)
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        let shot: PageController.Screenshot
        switch request {
        case .pick:
            return CommandResult()
        case .visible:
            shot = try await page.snapshotPNG()
        case .area(let css):
            let zoom = max(Double(page.webView.pageZoom), 0.01)
            shot = try await snapshot(css, cssViewportWidth: Double(page.webView.bounds.width) / zoom, of: page)
        case .element(let selector):
            let box = try await page.elementBox(input: ScreenshotElement.input(selector: selector))
            shot = try await snapshot(box.rect, cssViewportWidth: box.viewportWidth, of: page)
        case .page:
            shot = try await page.fullPagePNG()
        }
        copyToClipboard(shot)
        let state = page.state
        var result = try CommandResult.json(PageShot(id: id, title: state.title, url: state.url, width: shot.width, height: shot.height))
        result.images = [CommandImage(data: shot.data, mimeType: "image/png")]
        return result
    }

    private func snapshot(_ css: ScreenshotRect, cssViewportWidth: Double, of page: PageController) async throws -> PageController.Screenshot {
        let size = page.webView.bounds.size
        guard let rect = ScreenshotGeometry.viewRect(css, cssViewportWidth: cssViewportWidth,
                                                     viewWidth: Double(size.width), viewHeight: Double(size.height)) else {
            throw CommandError.unavailable("That part of the page isn't on screen.")
        }
        return try await page.snapshotPNG(of: CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height))
    }

    private func copyToClipboard(_ shot: PageController.Screenshot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(shot.data, forType: .png)
        showToast(String(localized: "Screenshot Copied"))
    }

    // MARK: The picker over the page

    func setScreenshotPickerMode(_ mode: ScreenshotMode) {
        guard screenshotPicker != nil else { return }
        if mode == .page {
            perform(CommandInvocation(.screenshotCapture, ["mode": .string(ScreenshotMode.page.rawValue)]))
        } else {
            screenshotPicker = mode
        }
    }

    func cancelScreenshotPicker() { screenshotPicker = nil }

    /// The box of the element under a point of the selected page's web view, in its points.
    func screenshotElementRect(at point: CGPoint) async -> CGRect? {
        guard let page = selectedPage else { return nil }
        let size = page.webView.bounds.size
        let input = ScreenshotElement.input(x: Double(point.x), y: Double(point.y), viewWidth: Double(size.width))
        guard let box = try? await page.elementBox(input: input),
              let rect = ScreenshotGeometry.viewRect(box.rect, cssViewportWidth: box.viewportWidth,
                                                     viewWidth: Double(size.width), viewHeight: Double(size.height))
        else { return nil }
        return CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
    }

    /// Ends the picker with what the user chose: a rectangle of the selected page's web view, in its points.
    func finishScreenshotPicker(viewRect rect: CGRect) {
        screenshotPicker = nil
        guard let page = selectedPage else { return NSSound.beep() }
        Task {
            do {
                copyToClipboard(try await page.snapshotPNG(of: rect))
            } catch {
                NSSound.beep()
            }
        }
    }
}

extension BrowserModel {
    static let screenshotCommands = [
        // One implementation for the user and agents: an agent shoots its own tab and never picks on screen (AR-02).
        CommandRunner([.screenshotCapture, .screenshotCopyPage]) { model, invocation, source in
            let context = model.commandContext(for: source)
            let id = try model.commandTab(invocation, context)
            return try await model.runScreenshot(invocation, in: model.commandSession(context), tab: id,
                                                 canPick: !context.isAgent && invocation.string("id") == nil)
        },
    ]
}
