#if DEBUG
import BrowserCore
import Foundation
import WebEngine

/// The file viewer, in real WebKit: JSON, Markdown, CSV and code files open formatted,
/// `viewer.toggleRaw` shows the raw text and back, and an HTML page that only holds a `<pre>` is
/// left alone. Runs alone with `-SmokeOnly viewer`.
extension SmokeTest {
    static func checkViewer(model: BrowserModel) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("koru-viewer-smoke", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = [
            "data.json": #"{"name": "Koru", "tags": ["fast", "small"], "nested": {"deep": {"deeper": [1, 2]}}}"#,
            "notes.md": "# Notes\n\nSome **bold** text.\n\n- one\n- two\n",
            "table.csv": "name,count\n\"a, b\",1\nc,2\n",
            "main.swift": "let answer = 42 // the answer\n",
            // A control character before the scheme: the URL parser drops it, so this is javascript: (JSB4-1).
            "hostile.md": "[a](\u{1}javascript:document.title='owned') [b](\u{1f}JavaScript:void(0)) ![c](\u{1}javascript:x) [ok](https://example.com/)\n",
        ]
        for (name, text) in files { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the viewer") }
        let page = model.page(for: tab)

        /// Opens a file and answers `probe` (a script body) once the page answers something else than "".
        func show(_ name: String, probe: String) async throws -> String {
            page.webView.loadFileURL(folder.appendingPathComponent(name), allowingReadAccessTo: folder)
            var answer = ""
            for _ in 0..<50 {
                try await Task.sleep(for: .milliseconds(200))
                if page.webView.isLoading { continue }
                answer = await page.pageValue(probe) ?? ""
                if !answer.isEmpty { break }
            }
            return answer
        }

        let json = try await show("data.json", probe: "return document.querySelector('.kv-json') ? String(document.querySelectorAll('.kv-json details').length) : '';")
        try expect((Int(json) ?? 0) >= 3, "a JSON file opens as a tree (\(json) nodes)")
        let markdown = try await show("notes.md", probe: "const h = document.querySelector('.kv-markdown h1'); return h ? [h.textContent, document.querySelectorAll('.kv-markdown li').length].join(',') : '';")
        try expect(markdown == "Notes,2", "a Markdown file opens rendered (\(markdown))")
        let csv = try await show("table.csv", probe: "const t = document.querySelector('.kv-grid'); return t ? [t.rows.length, t.rows[1].cells[0].textContent].join(',') : '';")
        try expect(csv == "3,a, b", "a CSV file opens as a table (\(csv))")
        let links = try await show("hostile.md", probe: "const v = document.querySelector('.kv-markdown'); return v ? [...v.querySelectorAll('a[href], img[src]')].map((e) => new URL(e.href || e.src).protocol).join(',') : '';")
        try expect(links == "https:", "a Markdown file's links keep only web addresses (\(links))")
        let code = try await show("main.swift", probe: "const k = document.querySelector('.kv-view .kv-keyword'); return k ? k.textContent : '';")
        try expect(code == "let", "a Swift file opens with colored code (\(code))")

        let raw = try await model.run(CommandInvocation(.viewerToggleRaw))
        let rawShown = await page.pageValue("return [document.querySelector('body > pre').hidden, document.querySelector('.kv-view').hidden].join(',');")
        try expect(raw.text.contains("raw") && rawShown == "false,true", "viewer.toggleRaw shows the raw text (\(rawShown ?? "nil"))")
        let formatted = try await model.run(CommandInvocation(.viewerToggleRaw))
        try expect(formatted.text.contains("formatted"), "viewer.toggleRaw shows it formatted again")

        page.webView.loadHTMLString("<html><head><title>Pre page</title></head><body><pre># Not a file</pre></body></html>", baseURL: URL(string: "https://viewer-test.example/readme.md"))
        try await waitUntil("the HTML page loads") { page.webView.title == "Pre page" && !page.webView.isLoading }
        try await Task.sleep(for: .milliseconds(300))
        let untouched = await page.pageValue("return String(document.querySelector('.kv-view') === null);")
        try expect(untouched == "true", "an HTML page is never formatted")
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
    }
}
#endif
