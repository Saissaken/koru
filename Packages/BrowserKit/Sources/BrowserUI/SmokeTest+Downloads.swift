#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Downloads from pages, commands and agents, and where files go.
extension SmokeTest {
    /// A page's download and `downloads.start` both land in the Downloads folder, with unique names.
    static func checkDownloads(model: BrowserModel) async throws {
        func finished(_ count: Int) -> Bool {
            model.downloads.items.count == count && model.downloads.items.allSatisfy { $0.state == .finished }
        }
        let count = model.tabs.tabs.count
        let previous = model.tabs.selectedID

        // A file the page can't show is downloaded instead of failing silently.
        model.openInNewTab(URL(string: "data:application/octet-stream;base64,a29ydQ==")!)
        guard let fileTab = model.tabs.selectedID, fileTab != previous else { return try expect(false, "a tab opens for the file") }
        try await waitUntil("a file the page can't show is downloaded (\(model.downloads.items.map(\.statusText)))") { finished(1) }
        try expect(model.isShowingDownloads, "the downloads panel shows when a download starts")
        guard let first = model.downloads.items.first, let firstFile = first.fileURL else { return try expect(false, "the download has a file") }
        try expect((try? String(contentsOf: firstFile, encoding: .utf8)) == "koru", "the file has the page's bytes (\(firstFile.lastPathComponent))")
        model.close(fileTab)
        if let previous { model.select(previous) }
        try expect(model.tabs.tabs.count == count, "the file's tab closes")

        try await model.run(CommandInvocation(.downloadsStart, ["url": .string("https://example.com/")]))
        try await waitUntil("downloads.start downloads an address") { finished(2) }
        guard let page = model.downloads.items.first?.fileURL else { return try expect(false, "downloads.start saves a file") }
        try expect((try? String(contentsOf: page, encoding: .utf8))?.contains("Example Domain") == true, "the saved page is complete")
        try expect((model.downloads.items.first?.receivedBytes ?? 0) > 0, "a finished download knows its size")

        model.showDownloads(false)
        try await model.run(CommandInvocation(.downloadsStart, ["url": .string("https://example.com/")]), from: .agent("Smoke"))
        let deadline = ContinuousClock.now + .seconds(30)
        while !finished(3), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(200)) }
        try expect(finished(3), "agents can download (\(model.downloads.items.map { "\($0.fileName) \($0.state.rawValue) \($0.statusText)" }))")
        try expect(!model.isShowingDownloads, "an agent's download doesn't open the panel")
        try expect(model.downloads.items[0].fileName != model.downloads.items[1].fileName, "the same file twice gets a new name (\(model.downloads.items[0].fileName))")

        let list = try await model.run(CommandInvocation(.downloadsList), from: .agent("Smoke")).text
        try expect(list.contains(model.downloads.items[0].id.uuidString) && list.contains("\"finished\""), "downloads.list returns the agent's as JSON")
        try expect(!list.contains(first.id.uuidString), "agents don't see the user's downloads")
        do {
            try await model.run(CommandInvocation(.downloadsCancel, ["id": .string(first.id.uuidString)]))
            try expect(false, "a finished download can't be cancelled")
        } catch is CommandError {}
        do {
            try await model.run(CommandInvocation(.downloadsOpen, ["id": .string(first.id.uuidString)]), from: .agent("Smoke"))
            try expect(false, "agents can't open files")
        } catch is CommandError {}

        try perform(model, "downloads", expecting: "command")
        try await waitUntil("⌘T Downloads shows the panel") { model.isShowingDownloads }
        try expect(model.suggestions(for: "open download").contains { $0.id.hasPrefix("command:downloads.open") }, "⌘T can open a download")
        let before = model.downloads.items.map(\.id)
        try expect(model.suggestions(for: "watch this page").contains { $0.id.hasPrefix("command:watch.add") }, "⌘T can watch a page")
        try await model.run(CommandInvocation(.downloadsClear))
        try expect(model.downloads.items.isEmpty && FileManager.default.fileExists(atPath: page.path), "downloads.clear empties the list and keeps the files")
        try expect(model.toast?.actionTitle != nil, "clearing downloads shows Undo")
        try await model.run(CommandInvocation(.toastUndo))
        try expect(model.downloads.items.map(\.id) == before && model.toast == nil, "Undo puts the downloads back in order")
        try await model.run(CommandInvocation(.downloadsClear))
        try expect(model.downloads.items.isEmpty, "downloads.clear clears again after Undo")
        model.showDownloads(false)

        // Where files go: a folder Koru may write to works by path, a relative one is refused, the default resets.
        let chosen = model.directory.appendingPathComponent("Chosen Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        try await model.run(CommandInvocation(.settingsDownloadFolder, ["path": .string(chosen.path)]))
        try expect(model.settings.downloadLocation != nil, "settings.downloadFolder sets a folder")
        do {
            try await model.run(CommandInvocation(.settingsDownloadFolder, ["path": .string("relative/folder")]))
            try expect(false, "a relative download folder is refused")
        } catch is CommandError {}
        try await model.run(CommandInvocation(.settingsDownloadFolder, ["path": .string(model.downloadManager.defaultFolder.path)]))
        try expect(model.settings.downloadLocation == nil, "the Downloads folder is the default again")
        let asks = model.settings.asksWhereToSave
        try await model.run(CommandInvocation(.settingsAskWhereToSave))
        try expect(model.settings.asksWhereToSave != asks, "settings.askWhereToSave toggles")
        try await model.run(CommandInvocation(.settingsAskWhereToSave, ["enabled": .boolean(false)]))
        try expect(!model.settings.asksWhereToSave, "settings.askWhereToSave enabled=false turns it off")
    }
}
#endif
