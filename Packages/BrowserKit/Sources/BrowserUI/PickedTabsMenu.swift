import BrowserCore
import SwiftUI

/// What a sidebar row knows about the tabs picked with ⌘-click and ⇧-click.
struct PickedTabs {
    enum Pick { case add, range }

    var isPicked = false
    /// How many tabs are picked in all.
    var count = 0
    /// The other profiles, for Move to Profile.
    var otherProfiles: [Profile] = []
    /// ⌘-click (`add`) or ⇧-click (`range`) on this row.
    var pick: (Pick) -> Void = { _ in }
    /// Runs a command on the picked tabs.
    var run: (CommandID, [String: CommandValue]) -> Void = { _, _ in }
}

/// A picked row's context menu: every item acts on all the picked tabs at once.
struct PickedTabsMenu: View {
    let picked: PickedTabs
    let folders: [String]

    var body: some View {
        if !folders.isEmpty {
            Menu("Move \(picked.count) Tabs to Folder") {
                ForEach(folders, id: \.self) { name in
                    Button(name) { picked.run(.tabsMoveSelected, ["folder": .string(name)]) }
                }
                Divider()
                Button("Remove from Folder") { picked.run(.tabsMoveSelected, ["folder": .string("")]) }
            }
        }
        if !picked.otherProfiles.isEmpty {
            Menu("Move \(picked.count) Tabs to Profile") {
                ForEach(picked.otherProfiles) { profile in
                    Button(profile.name) { picked.run(.tabsMoveSelected, ["profile": .string(profile.id.uuidString)]) }
                }
            }
        }
        Divider()
        Button("Copy \(picked.count) Links as Markdown") { picked.run(.tabsCopyAsMarkdown, [:]) }
        Button("Save \(picked.count) Tabs to Folder…") { picked.run(.tabsSaveToFolder, [:]) }
        Divider()
        Button("Close \(picked.count) Tabs") { picked.run(.tabsCloseSelected, [:]) }
    }
}
