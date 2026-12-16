import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Find in page and Save as PDF, the parts that need no window: agents use them on their own
/// tabs, and the window adds the find bar, the save panel and printing on top
/// (`BrowserWindowController+Page.swift`).
extension BrowserModel {
    /// Looks for text in a tab. WebKit selects and scrolls to the match.
    func findText(_ text: String, in id: Tab.ID, of session: ProfileSession? = nil) async throws -> CommandResult {
        let page = (session ?? self.session).page(for: id)
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        try await waitWhileLoading(page)
        let found = await page.find(text)
        return try .json(FoundText(tab: id, text: text, found: found))
    }

    /// Saves a tab as a PDF at `path` (see `PDFExport.destination`). Agents write inside Downloads only.
    func savePDF(of id: Tab.ID, of session: ProfileSession? = nil, to path: String?, byAgent: Bool) async throws -> CommandResult {
        let page = (session ?? self.session).page(for: id)
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        try await waitWhileLoading(page)
        let url = try PDFExport.destination(path: path, title: page.state.title, downloads: Self.downloadsFolder, onlyInDownloads: byAgent)
        return try await writePDF(of: page, to: url, tab: id)
    }

    func writePDF(of page: PageController, to url: URL, tab id: Tab.ID) async throws -> CommandResult {
        let data = try await page.pdfData()
        guard PDFExport.isPDF(data) else { throw CommandError.unavailable("The page couldn't be turned into a PDF. Try again once it loads.") }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        return try .json(SavedPDF(tab: id, path: url.path, bytes: data.count))
    }

    static var downloadsFolder: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
    }
}

struct FoundText: Encodable {
    var tab: UUID
    var text: String
    var found: Bool
}

struct SavedPDF: Encodable {
    var tab: UUID
    var path: String
    var bytes: Int
}
