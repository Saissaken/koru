import BrowserCore
import SwiftUI

/// A folder of tabs in the sidebar, like "Projects", above its tabs. A click collapses or
/// expands it; the context menu renames, nests or deletes it. Every action is a `folders.*` command.
struct TabFolderHeader: View {
    let model: BrowserModel
    let header: SidebarFolderHeader
    /// Every folder's name, for Move to Folder.
    var folders: [String] = []
    @State private var hovering = false

    /// The id the sidebar scrolls to, to show a folder's header.
    static func scrollID(_ name: String) -> String { "folder:" + name }

    private var name: String { header.folder.name }
    private var isCollapsed: Bool { header.folder.isCollapsed }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                .frame(width: 10)
            Image(systemName: header.folder.live != nil ? "antenna.radiowaves.left.and.right" : isCollapsed ? "folder" : "folder.fill")
                .font(.system(size: 11))
            if model.renamingFolder == name {
                // A nested folder's field holds only its own level: "Docs", not "Work / Docs".
                TabNameField(name: header.title) { newName in
                    // An empty name is refused, not joined to the parent as "Work / ".
                    if let newName = TabFolder.name(newName) {
                        let full = TabFolder.parent(of: name).map { $0 + TabFolder.separator + newName } ?? newName
                        run(.foldersRename, ["name": .string(name), "newName": .string(full)])
                    } else {
                        model.endRenamingFolder()
                    }
                }
            } else {
                Text(verbatim: header.title).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 0)
            if isCollapsed || hovering {
                Text(verbatim: "\(header.tabCount)").monospacedDigit().foregroundStyle(.tertiary)
            }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .padding(.top, 4)
        .contentShape(Rectangle())
        // While its name is edited, a click places the cursor instead.
        .onTapGesture { if model.renamingFolder != name { toggle() } }
        .onHover { hovering = $0 }
        .contextMenu { menu }
        .motion(Motion.quick, value: isCollapsed)
        .accessibilityElement(children: model.renamingFolder == name ? .contain : .ignore)
        .accessibilityLabel(Text(verbatim: header.title))
        .accessibilityValue(isCollapsed ? Text("Collapsed, \(header.tabCount) tabs") : Text("\(header.tabCount) tabs"))
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityAction(.default, toggle)
        .accessibilityAction(named: Text("Rename Folder")) { run(.foldersRename, ["name": .string(name)]) }
        .accessibilityAction(named: Text("Delete Folder")) { run(.foldersDelete, ["name": .string(name)]) }
    }

    @ViewBuilder private var menu: some View {
        Button(isCollapsed ? LocalizedStringKey("Expand Folder") : LocalizedStringKey("Collapse Folder"), action: toggle)
        if header.folder.live != nil { Button("Check Live Folder Now") { run(.foldersRefresh, ["name": .string(name)]) } }
        Button("Rename Folder…") { run(.foldersRename, ["name": .string(name)]) }
        Button("New Folder Inside") { run(.foldersCreate, ["in": .string(name)]) }
        moveMenu
        Divider()
        Button("Delete Folder") { run(.foldersDelete, ["name": .string(name)]) }
    }

    /// Move to Folder with every folder it can go in, and out to the top level when nested.
    @ViewBuilder private var moveMenu: some View {
        let targets = folders.filter { model.tabs.canMoveFolder(name, into: $0) }
        if !targets.isEmpty {
            Menu("Move to Folder") {
                ForEach(targets, id: \.self) { target in
                    Button(target) { move(to: target) }
                }
            }
        }
        if TabFolder.parent(of: name) != nil {
            Button("Move Out of Folder") { move(to: nil) }
        }
    }

    private func move(to target: String?) {
        run(.foldersMoveToFolder, ["name": .string(name), "folder": .string(target ?? "")])
    }

    private func toggle() { run(.foldersToggle, ["name": .string(name)]) }

    private func run(_ id: CommandID, _ arguments: [String: CommandValue]) {
        model.perform(CommandInvocation(id, arguments))
    }
}
