// The smallest Mac browser on the system WebKit: one window, one WKWebView, nothing added to
// pages. bench.py runs it next to Safari and Koru ("plain"), so a gap between Koru and Safari can
// be split into what WKWebView itself costs and what Koru adds. Built by build.sh; not shipped.
import AppKit
import WebKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var webView: WKWebView?

    // AppKit hands over a URL it was launched with before this runs, and open(urls:) has made the
    // window by then: one window only.
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard webView == nil else { return }
        let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1024, height: 700),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.contentView = webView
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        self.webView = webView
        NSApp.activate()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.last else { return }
        if webView == nil { applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification)) }
        webView?.load(URLRequest(url: url))
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
}
