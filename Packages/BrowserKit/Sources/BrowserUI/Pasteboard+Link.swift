import AppKit
import BrowserCore

extension NSPasteboard {
    /// Copies a page link the way Safari does: plain address, URL and a titled HTML link, so
    /// each app pastes the richest form it takes.
    @MainActor
    func copyLink(_ url: URL, title: String) {
        let link = LinkClipboard(url: url, title: title)
        clearContents()
        declareTypes([.string, .URL, .html, NSPasteboard.PasteboardType("public.url-name")], owner: nil)
        setString(link.plainText, forType: .string)
        setString(link.plainText, forType: .URL)
        setString(link.html, forType: .html)
        setString(link.title, forType: NSPasteboard.PasteboardType("public.url-name"))
    }
}
