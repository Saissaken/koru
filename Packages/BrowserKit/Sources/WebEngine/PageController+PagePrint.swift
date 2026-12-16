import AppKit
import WebKit

/// The page's own Print button (`window.print()`): tickets, invoices, boarding passes.
///
/// WebKit asks the app through a delegate method that has no public name, so it is declared by
/// its selector, like screen sharing. Without it the button did nothing. It opens the same print
/// panel as ⌘P.
extension PageController {
    @objc(_webView:printFrame:pdfFirstPageSize:completionHandler:)
    public func webView(_ webView: WKWebView, printFrame frame: AnyObject?, pdfFirstPageSize size: CGSize, completionHandler: @escaping @MainActor @Sendable () -> Void) {
        // A tab nobody sees (an agent's) can't open a panel; a page can't stack print panels; and
        // a page (or an ad frame, with a timer) can't bring Koru in front of the app you're using.
        guard NSApp.isActive, let window = webView.window, window.isVisible, window.attachedSheet == nil else {
            completionHandler()
            return
        }
        let operation = printOperation()
        let finished = PrintFinished(completionHandler)
        operation.runModal(for: window, delegate: finished,
                           didRun: #selector(PrintFinished.printOperationDidRun(_:success:contextInfo:)), contextInfo: nil)
    }
}

/// Tells WebKit the print panel closed, so the page's script goes on.
@MainActor
private final class PrintFinished: NSObject {
    private var completion: (@MainActor @Sendable () -> Void)?
    /// Kept alive until the panel closes: the print operation doesn't retain its delegate.
    private static var running: Set<PrintFinished> = []

    init(_ completion: @escaping @MainActor @Sendable () -> Void) {
        self.completion = completion
        super.init()
        Self.running.insert(self)
    }

    @objc func printOperationDidRun(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        completion?()
        completion = nil
        Self.running.remove(self)
    }
}
