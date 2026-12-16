import AppKit
import BrowserCore
import WebKit

/// Remembers the last click or key press in a page, so a permission request can tell whether you
/// just did something there (`UserActivation`). A page's script can't fake this: it is read from
/// the app's own events, not from the page.
@MainActor
enum UserInputTracker {
    private static var monitor: Any?
    private static weak var lastWebView: WKWebView?
    private static var lastInput: Date?

    /// Starts listening once, for every page.
    static func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { event in
            MainActor.assumeIsolated { record(event) }
            return event
        }
    }

    /// Whether you clicked or typed in this page in the last few seconds.
    static func hadRecentInput(in webView: WKWebView, now: Date = Date()) -> Bool {
        lastWebView === webView && UserActivation.isActive(lastInput: lastInput, now: now)
    }

    private static func record(_ event: NSEvent) {
        guard let window = event.window else { return }
        let target: NSView?
        if event.type == .keyDown {
            // ⌘ shortcuts go to Koru, not to the page.
            guard !event.modifierFlags.contains(.command) else { return }
            target = window.firstResponder as? NSView
        } else if let content = window.contentView {
            let point = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            target = content.hitTest(point)
        } else {
            target = nil
        }
        guard let target,
              let webView = sequence(first: target, next: { $0.superview }).lazy.compactMap({ $0 as? WKWebView }).first else { return }
        lastWebView = webView
        lastInput = Date()
    }
}
