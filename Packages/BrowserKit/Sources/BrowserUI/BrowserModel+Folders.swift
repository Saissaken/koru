import BrowserCore
import Foundation

/// Folders of tabs in the sidebar. The rules live in `TabFolders.swift` (BrowserCore); this runs
/// the commands on the current profile's tabs.
extension BrowserModel {
    func runFolderCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .foldersCreate:
            let tab = try invocation.string("id").map(tabID)
            let name = session.editFolders { list in
                let name = list.createFolder(named: invocation.string("name"))
                if let tab { list.moveTab(tab, toFolder: name) }
                return name
            }
            // A folder made from the sidebar starts with its name selected, ready to type.
            if invocation.string("name") == nil { startRenamingFolder(name) }
            return CommandResult(name)
        case .foldersRename:
            let name = try folderName(invocation)
            guard let newName = invocation.string("newName") else {
                startRenamingFolder(name)
                return CommandResult()
            }
            renamingFolder = nil
            guard session.editFolders({ $0.renameFolder(name, to: newName) }) else {
                throw CommandError.unavailable("Another folder is called \"\(newName)\", or the name is empty.")
            }
            return CommandResult(TabFolder.name(newName) ?? newName)
        case .foldersDelete:
            let name = try folderName(invocation)
            session.editFolders { _ = $0.deleteFolder(name) }
            if renamingFolder == name { renamingFolder = nil }
        case .foldersToggle:
            let name = try folderName(invocation)
            let collapsed = session.editFolders { $0.setFolder(name, collapsed: invocation.boolean("collapsed")) }
            return CommandResult(collapsed == true ? String(localized: "Folder collapsed.") : String(localized: "Folder expanded."))
        case .tabsMoveToFolder:
            let id = try invocation.string("id").map(tabID) ?? requireSelected()
            session.editFolders { $0.moveTab(id, toFolder: invocation.string("folder")) }
        default:
            break
        }
        return CommandResult()
    }

    /// Ends editing a folder's name without changing it (Escape).
    func endRenamingFolder() { renamingFolder = nil }

    private func startRenamingFolder(_ name: String) {
        commandBar = nil
        if !settings.isSidebarVisible { settings.isSidebarVisible = true }
        renamingFolder = name
    }

    private func folderName(_ invocation: CommandInvocation) throws -> String {
        let raw = invocation.string("name") ?? ""
        guard tabs.folder(named: raw) != nil else { throw CommandError.invalidValue("folder name", raw) }
        return raw
    }
}
