import AppKit
import WebKit

/// Find in page, printing and PDFs, with WebKit's own public API.
extension PageController {
    /// Looks for text, case-insensitively and wrapping around. WebKit selects the match and scrolls
    /// to it. Answers whether the page contains the text.
    public func find(_ text: String, backwards: Bool = false) async -> Bool {
        let configuration = WKFindConfiguration()
        configuration.caseSensitive = false
        configuration.wraps = true
        configuration.backwards = backwards
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            webView.find(text, configuration: configuration) { result in
                continuation.resume(returning: result.matchFound)
            }
        }
    }

    /// The whole page as one PDF document.
    public func pdfData() async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
            webView.createPDF(configuration: WKPDFConfiguration()) { result in
                continuation.resume(with: result)
            }
        }
    }

    /// A print operation for the page, with the print panel. Run it as a sheet on the window.
    public func printOperation() -> NSPrintOperation {
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo.shared
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = false
        let operation = webView.printOperation(with: info)
        // WebKit's print view starts with no size, which prints blank pages.
        operation.view?.frame = webView.bounds
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        operation.jobTitle = state.title.isEmpty ? (state.url?.host ?? "") : state.title
        return operation
    }
}
