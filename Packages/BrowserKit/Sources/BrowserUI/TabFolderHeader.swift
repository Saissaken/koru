import BrowserCore
import SwiftUI

/// A folder of tabs in the sidebar, like "Projects", above its tabs. A click collapses or
/// expands it; the context menu renames or deletes it. Every action is a `folders.*` command.
struct TabFolderHeader: View {
    let model: BrowserModel
    let header: SidebarFolderHeader
    @State private var hovering = false

    /// The id the sidebar scrolls to, to show a folder's header.
    static func scrollID(_ name: String) -> String { "folder:" + name }

    private var name: String { header.folder.name }
    private var isCollapsed: Bool { header.folder.isCollapsed }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                .frame(width: 10)
            Image(systemName: isCollapsed ? "folder" : "folder.fill")
                .font(.system(size: 11))
            if model.renamingFolder == name {
                TabNameField(name: name) { newName in
                    if let newName {
                        run(.foldersRename, ["name": .string(name), "newName": .string(newName)])
                    } else {
                        model.endRenamingFolder()
                    }
                }
            } else {
                Text(verbatim: name).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 0)
            if isCollapsed || hovering {
                Text(verbatim: "\(header.tabCount)").monospacedDigit().foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 11, weight: .medium))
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
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(isCollapsed ? Text("Collapsed, \(header.tabCount) tabs") : Text("\(header.tabCount) tabs"))
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityAction(.default, toggle)
        .accessibilityAction(named: Text("Rename Folder")) { run(.foldersRename, ["name": .string(name)]) }
        .accessibilityAction(named: Text("Delete Folder")) { run(.foldersDelete, ["name": .string(name)]) }
    }

    @ViewBuilder private var menu: some View {
        Button(isCollapsed ? LocalizedStringKey("Expand Folder") : LocalizedStringKey("Collapse Folder"), action: toggle)
        Button("Rename Folder…") { run(.foldersRename, ["name": .string(name)]) }
        Divider()
        Button("Delete Folder") { run(.foldersDelete, ["name": .string(name)]) }
    }

    private func toggle() { run(.foldersToggle, ["name": .string(name)]) }

    private func run(_ id: CommandID, _ arguments: [String: CommandValue]) {
        model.perform(CommandInvocation(id, arguments))
    }
}
