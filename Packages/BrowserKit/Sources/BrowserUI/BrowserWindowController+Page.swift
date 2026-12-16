import AppKit
import BrowserCore
import UniformTypeIdentifiers
import WebEngine

/// Find in page, printing and Save as PDF: the window's part, with the find bar, the print sheet
/// and the save panel. Agents' versions run in `BrowserModel+Agents.swift` and never show UI.
extension BrowserWindowController {
    // MARK: Menu actions (Edit › Find, File)

    @objc public func findInPage(_ sender: Any?) { model.perform(CommandInvocation(.pageFindText)) }
    @objc public func findNextInPage(_ sender: Any?) { model.perform(CommandInvocation(.pageFindNext)) }
    @objc public func findPreviousInPage(_ sender: Any?) { model.perform(CommandInvocation(.pageFindPrevious)) }
    @objc public func printPage(_ sender: Any?) { model.perform(CommandInvocation(.pagePrint)) }
    @objc public func savePageAsPDF(_ sender: Any?) { model.perform(CommandInvocation(.pageSavePDF)) }
    @objc public func inspectPage(_ sender: Any?) { model.perform(CommandInvocation(.pageInspect)) }
    @objc public func showJavaScriptConsole(_ sender: Any?) { model.perform(CommandInvocation(.devShowConsole)) }
    @objc public func emptyCaches(_ sender: Any?) { model.perform(CommandInvocation(.devEmptyCaches)) }
    @objc public func disableCaches(_ sender: Any?) { model.perform(CommandInvocation(.devDisableCaches), showsResult: true) }
    @objc public func toggleResponsive(_ sender: Any?) { model.perform(CommandInvocation(.devResponsive), showsResult: true) }
    @objc public func presentAsBrowser(_ sender: Any?) {
        guard let identity = (sender as? NSMenuItem)?.representedObject as? String else { return }
        model.perform(CommandInvocation(.userAgentSetForSite, ["identity": .string(identity)]))
    }
    @objc public func makeDefaultBrowser(_ sender: Any?) { model.perform(CommandInvocation(.appMakeDefaultBrowser)) }

    func registerPageCommands() {
        model.handle(.pageFindText) { [weak self] invocation in
            guard let self else { throw CommandError.unavailable("No window is open.") }
            return try await self.findText(invocation)
        }
        model.handle(.pageFindNext) { [weak self] _ in
            try self?.findBarAction(.nextMatch) ?? CommandResult()
        }
        model.handle(.pageFindPrevious) { [weak self] _ in
            try self?.findBarAction(.previousMatch) ?? CommandResult()
        }
        model.handle(.pagePrint) { [weak self] _ in
            guard let self else { throw CommandError.unavailable("No window is open.") }
            return try self.printSelectedPage()
        }
        model.handle(.pageSavePDF) { [weak self] invocation in
            guard let self else { throw CommandError.unavailable("No window is open.") }
            let id = try invocation.string("id").map { try self.model.tabID($0) } ?? self.model.requireSelected()
            if let path = invocation.string("path"), !path.isEmpty {
                return try await self.model.savePDF(of: id, to: path, byAgent: false)
            }
            return try await self.savePDFWithPanel(id)
        }
    }

    /// Shows the find bar on the tab on screen. With text, fills it in and answers whether the page has it.
    private func findText(_ invocation: CommandInvocation) async throws -> CommandResult {
        let id = try invocation.string("id").map { try model.tabID($0) } ?? model.requireSelected()
        let text = invocation.string("text") ?? ""
        if id == model.tabs.selectedID {
            if !text.isEmpty { layout.findBar.setSearchText(text) }
            layout.findBar.perform(.showFindInterface)
        }
        guard !text.isEmpty else { return CommandResult() }
        return try await model.findText(text, in: id)
    }

    private func findBarAction(_ action: NSTextFinder.Action) throws -> CommandResult {
        guard model.selectedPage != nil else { throw CommandError.unavailable("No page is open.") }
        layout.findBar.perform(action)
        return CommandResult()
    }

    /// The print panel as a sheet on this window.
    private func printSelectedPage() throws -> CommandResult {
        guard let window else { throw CommandError.unavailable("No window is open.") }
        guard let page = model.selectedPage else { throw CommandError.unavailable("No page is open.") }
        let operation = page.printOperation()
        NSApp.activate()
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        return CommandResult()
    }

    private func savePDFWithPanel(_ id: Tab.ID) async throws -> CommandResult {
        guard let window else { throw CommandError.unavailable("No window is open.") }
        let page = model.page(for: id)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = PDFExport.fileName(forTitle: page.state.title)
        panel.directoryURL = BrowserModel.downloadsFolder
        NSApp.activate()
        guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return CommandResult("Cancelled.") }
        do {
            return try await model.writePDF(of: page, to: url, tab: id)
        } catch {
            _ = await NSAlert(error: error).beginSheetModal(for: window)
            throw error
        }
    }
}
