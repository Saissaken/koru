import AppKit
import BrowserCore
import Foundation

/// `tabs.copyAsMarkdown` and `tabs.saveToFolder`: the picked tabs (⌘-click, ⇧-click), or one
/// tab, as Markdown links or as `.webloc` files in a Finder folder. The text and file names come
/// from `TabLinks` (BrowserCore).
extension BrowserModel {
    static let tabLinkCommands = [
        CommandRunner([.tabsCopyAsMarkdown, .tabsSaveToFolder]) { model, invocation, _ in try await model.runTabLinkCommand(invocation) },
    ]

    private func runTabLinkCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        let links = try linksToTakeAway(invocation)
        switch invocation.id {
        case .tabsCopyAsMarkdown:
            let text = TabLinks.markdown(links)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            session.tabSelection.clear()
            let message = links.count == 1 ? String(localized: "Copied 1 link as Markdown.") : String(localized: "Copied \(links.count) links as Markdown.")
            showToast(message, symbol: "link")
            return CommandResult(text)
        case .tabsSaveToFolder:
            guard let folder = await chooseFolderForLinks(count: links.count) else { return CommandResult(String(localized: "Cancelled.")) }
            let saved = try saveLinks(links, in: folder)
            session.tabSelection.clear()
            let message = saved == 1 ? String(localized: "Saved 1 link to \(folder.lastPathComponent).")
                : String(localized: "Saved \(saved) links to \(folder.lastPathComponent).")
            showToast(message, symbol: "folder")
            return CommandResult(message)
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    /// The picked tabs, top to bottom, or the `id` tab, or the current one. Addresses lose the
    /// tracking parameters `tabs.copyLink` takes off too.
    private func linksToTakeAway(_ invocation: CommandInvocation) throws -> [TabLinks.Link] {
        var ids = session.tabSelection.ids(in: session.listedTabs.map(\.id))
        if ids.isEmpty { ids = [try invocation.string("id").map(tabID) ?? requireSelected()] }
        let permissions = session.permissions
        let links = TabLinks.links(ids.compactMap { tabs.tab($0) }).map { link in
            TabLinks.Link(title: link.title, url: LinkTracking.stripped(link.url) { permissions.decision(.cleanLinks, for: $0) } ?? link.url)
        }
        guard !links.isEmpty else { throw CommandError.unavailable("No page is open.") }
        return links
    }

    /// A folder panel, where a new folder can be made. Nil when cancelled.
    private func chooseFolderForLinks(count: Int) async -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Save")
        panel.message = count == 1 ? String(localized: "Choose a folder for the link.") : String(localized: "Choose a folder for the \(count) links.")
        commandBar = nil
        let window = NSApp.keyWindow
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        return response == .OK ? panel.url : nil
    }

    /// Writes one `.webloc` per link, never over a file already there. Returns how many.
    private func saveLinks(_ links: [TabLinks.Link], in folder: URL) throws -> Int {
        let present = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let names = TabLinks.fileNames(for: links, taken: Set(present))
        do {
            for (link, name) in zip(links, names) {
                try TabLinks.webloc(link.url).write(to: folder.appendingPathComponent(name), options: .withoutOverwriting)
            }
        } catch {
            throw CommandError.unavailable("Couldn't save in \(folder.path): \(error.localizedDescription)")
        }
        return links.count
    }
}
