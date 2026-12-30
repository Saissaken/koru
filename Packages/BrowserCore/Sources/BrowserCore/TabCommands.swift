import Foundation

// Tabs: open, close, move, containers, folders, the Archive and sleep.
extension CommandID {
    // Tabs
    public static let tabsNew: CommandID = "tabs.new"
    public static let tabsOpen: CommandID = "tabs.open"
    public static let tabsList: CommandID = "tabs.list"
    public static let tabsSelect: CommandID = "tabs.select"
    public static let tabsClose: CommandID = "tabs.close"
    public static let tabsReopen: CommandID = "tabs.reopen"
    public static let tabsPasteAndGo: CommandID = "tabs.pasteAndGo"
    public static let tabsRecentlyClosed: CommandID = "tabs.recentlyClosed"
    public static let tabsNext: CommandID = "tabs.next"
    public static let tabsPrevious: CommandID = "tabs.previous"
    public static let tabsCopyLink: CommandID = "tabs.copyLink"
    public static let tabsEditAddress: CommandID = "tabs.editAddress"
    public static let tabsSelectPosition: CommandID = "tabs.selectPosition"
    public static let tabsMove: CommandID = "tabs.move"
    public static let tabsPlace: CommandID = "tabs.place"
    public static let tabsMute: CommandID = "tabs.mute"
    public static let tabsDuplicate: CommandID = "tabs.duplicate"
    public static let tabsCloseOthers: CommandID = "tabs.closeOthers"
    public static let tabsCloseBelow: CommandID = "tabs.closeBelow"
    public static let tabsRename: CommandID = "tabs.rename"
    public static let tabsPin: CommandID = "tabs.pin"
    public static let tabsUnpin: CommandID = "tabs.unpin"
    public static let tabsCleanUp: CommandID = "tabs.cleanUp"
    public static let tabsCloseDuplicates: CommandID = "tabs.closeDuplicates"
    // Containers
    public static let tabsOpenInContainer: CommandID = "tabs.openInContainer"
    public static let containersList: CommandID = "containers.list"
    public static let containersRemove: CommandID = "containers.remove"
    // Folders
    public static let foldersCreate: CommandID = "folders.create"
    public static let foldersRename: CommandID = "folders.rename"
    public static let foldersDelete: CommandID = "folders.delete"
    public static let foldersToggle: CommandID = "folders.toggle"
    public static let foldersMoveToFolder: CommandID = "folders.moveToFolder"
    public static let foldersPlace: CommandID = "folders.place"
    public static let tabsMoveToFolder: CommandID = "tabs.moveToFolder"
    // Archive
    public static let tabsArchive: CommandID = "tabs.archive"
    public static let tabsRestoreArchived: CommandID = "tabs.restoreArchived"
    public static let settingsArchiveAfter: CommandID = "settings.archiveAfter"
    // Sleep on demand
    public static let tabsSleep: CommandID = "tabs.sleep"
    public static let tabsSleepOthers: CommandID = "tabs.sleepOthers"
    // Tab keys
    public static let tabsRecentNext: CommandID = "tabs.recentNext"
    public static let tabsRecentPrevious: CommandID = "tabs.recentPrevious"
}

extension CommandCatalog {
    static let tabsAndFoldersCommands: [CommandDescriptor] = [
        // Tabs
        .init(.tabsNew, title: "New Tab", summary: "Opens a new tab with an address or a search. Without text, opens the command bar.",
              keywords: ["open", "add"], arguments: [.init("text", required: false, summary: "An address or words to search for.")], symbol: "plus"),
        .init(.tabsPasteAndGo, title: "Paste and Go", summary: "Opens the address on the clipboard in a new tab, or searches its text.",
              keywords: ["clipboard", "paste", "open", "url"], symbol: "doc.on.clipboard", availableToAgents: false),
        .init(.tabsOpen, title: "Open", summary: "Opens an address or a search in the current tab, or in a new one.",
              keywords: ["go", "navigate", "url"],
              arguments: [.init("text", summary: "An address or words to search for."),
                          .init("newTab", .boolean, required: false, summary: "Open in a new tab. Default false.")],
              symbol: "globe", showsInCommandBar: false),
        .init(.tabsList, title: "List Tabs", summary: "Lists the tabs of the active profile with their ids, titles and addresses.",
              symbol: "list.bullet", showsInCommandBar: false),
        .init(.tabsSelect, title: "Switch to Tab",
              summary: "Switches to a tab by its id from tabs.list. With add or range, picks several tabs instead: ⌘-click and ⇧-click in the sidebar.",
              arguments: [.init("id", summary: "The tab id."),
                          .init("add", .boolean, required: false, summary: "true adds the tab to the picked tabs, or takes it out (⌘-click)."),
                          .init("range", .boolean, required: false, summary: "true picks every tab from the one picked last to this one (⇧-click).")],
              symbol: "square.on.square", showsInCommandBar: false),
        .init(.tabsClose, title: "Close Tab", summary: "Closes a tab by id, or the current tab.",
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")], symbol: "xmark", isDestructive: true),
        .init(.tabsReopen, title: "Reopen Closed Tab", summary: "Reopens a closed tab by its id from tabs.recentlyClosed, or the one closed most recently.",
              keywords: ["undo", "restore"],
              arguments: [.init("id", required: false, summary: "A closed tab's id. Default: the latest.")], symbol: "arrow.uturn.backward"),
        .init(.tabsRecentlyClosed, title: "Recently Closed Tabs", summary: "Lists the tabs closed recently, latest first, to reopen one. Agents get them as JSON.",
              keywords: ["history", "undo", "restore", "closed"], symbol: "clock.arrow.circlepath"),
        .init(.tabsArchive, title: "Archive Tab", summary: "Closes a tab into the Archive, to bring back from ⌘T or the sidebar. Default: the current tab.",
              keywords: ["archive", "put away", "later", "close"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "archivebox", availableToAgents: false),
        .init(.tabsRestoreArchived, title: "Archived Tabs", summary: "Opens an archived tab again by its id, or lists the Archive in ⌘T to pick one.",
              keywords: ["archive", "restore", "unarchive", "old tabs", "closed"],
              arguments: [.init("id", required: false, summary: "An archived tab's id. Default: show the Archive.")],
              symbol: "archivebox.fill", availableToAgents: false),
        .init(.tabsSleep, title: "Sleep Tab",
              summary: "Puts a tab to sleep now to free its memory; it reloads when you open it. The tab on screen first hands over to the one used last. Default: the current tab.",
              keywords: ["hibernate", "unload", "discard", "free memory", "suspend"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "moon.zzz", availableToAgents: false),
        .init(.tabsSleepOthers, title: "Sleep Other Tabs",
              summary: "Puts every other tab to sleep now. Tabs on screen, playing media, holding text you typed or used by agents stay awake.",
              keywords: ["hibernate", "unload", "discard", "free memory", "suspend", "all tabs"],
              arguments: [.init("id", required: false, summary: "The tab to keep awake. Default: the current tab.")],
              symbol: "moon.zzz.fill", availableToAgents: false),
        .init(.tabsNext, title: "Next Tab", summary: "Switches to the tab below.", symbol: "chevron.down", availableToAgents: false),
        .init(.tabsPrevious, title: "Previous Tab", summary: "Switches to the tab above.", symbol: "chevron.up", availableToAgents: false),
        .init(.tabsCopyLink, title: "Copy Link", summary: "Copies a tab's address: the tab id, or the current tab.", keywords: ["url", "share"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")], symbol: "link"),
        .init(.tabsEditAddress, title: "Edit Address", summary: "Opens the command bar with the current tab's address, to change it.",
              keywords: ["location", "url", "address bar"], symbol: "character.cursor.ibeam", availableToAgents: false),
        .init(.tabsSelectPosition, title: "Switch to Tab by Position", summary: "Switches to the tab at a position in the sidebar, from 1; 9 is the last tab.",
              arguments: [.init("position", .integer, summary: "1 to 9. 9 is the last tab.")], symbol: "number",
              showsInCommandBar: false, availableToAgents: false),
        .init(.tabsMove, title: "Move Tab", summary: "Moves a tab to a position in tabs.list, counted from 0. In the sidebar, drag it.",
              keywords: ["reorder", "drag", "order"],
              arguments: [.init("id", summary: "The tab id."), .init("index", .integer, summary: "The new position, from 0."),
                          .init("folder", required: false, summary: "The sidebar folder it lands in; empty: out of folders. Default: its folder now.")],
              symbol: "arrow.up.arrow.down", showsInCommandBar: false),
        .init(.tabsPlace, title: "Place in Sidebar",
              summary: "Moves a tab or a favorite to an exact place in the sidebar: the favorites, the pinned tabs or the tabs below the line. In the sidebar, drag it.",
              keywords: ["drag", "drop", "move", "reorder", "favorite", "pin", "folder"],
              arguments: [.init("id", summary: "The tab id or the favorite id."),
                          .init("section", summary: "\"favorites\", \"pinned\" or \"tabs\"."),
                          .init("before", required: false, summary: "The id of the tab or favorite it goes before. Default: last."),
                          .init("beforeFolder", required: false, summary: "The folder it goes before, instead of a tab."),
                          .init("folder", required: false, summary: "The sidebar folder it goes in. Default: out of folders.")],
              symbol: "arrow.up.and.down.and.arrow.left.and.right", showsInCommandBar: false, availableToAgents: false),
        .init(.tabsMute, title: "Mute or Unmute Tab", summary: "Silences a tab, or lets it play sound again. Click the speaker in its row for the same.",
              keywords: ["mute", "unmute", "silence", "sound", "audio", "speaker", "quiet"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab."),
                          .init("muted", .boolean, required: false, summary: "true mutes, false unmutes. Default: the opposite of now.")],
              symbol: "speaker.slash", availableToAgents: false),
        .init(.tabsDuplicate, title: "Duplicate Tab", summary: "Opens the same page in a new tab right below it: the tab id, or the current tab.",
              keywords: ["copy", "clone", "again"], arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "plus.square.on.square"),
        .init(.tabsCloseOthers, title: "Close Other Tabs", summary: "Closes every tab in the sidebar's list but this one. Favorites stay; ⌘Z brings the tabs back.",
              keywords: ["close all", "only this tab", "clean up"], arguments: [.init("id", required: false, summary: "The tab to keep. Default: the current tab.")],
              symbol: "xmark.square", availableToAgents: false, isDestructive: true),
        .init(.tabsCloseBelow, title: "Close Tabs Below", summary: "Closes the tabs below this one in the sidebar's list. ⌘Z brings them back.",
              keywords: ["close all below", "clean up"], arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "arrow.down.to.line", availableToAgents: false, isDestructive: true),
        .init(.tabsRename, title: "Rename Tab",
              summary: "Gives a tab a name of its own, kept over the page's title. Without a title, edits the name in the sidebar; an empty one goes back to the page's title.",
              keywords: ["name", "title", "label"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab."),
                          .init("title", required: false, summary: "The new name. Empty: back to the page's title.")],
              symbol: "pencil"),
        .init(.tabsPin, title: "Pin Tab",
              summary: "Keeps a tab above the line at the top of the sidebar, on the page it shows now. A pinned tab is never archived, and closing it takes it back to that page. With a position or a folder, moves a pinned tab.",
              keywords: ["pin", "keep", "stick", "pinned", "arc"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab."),
                          .init("position", .integer, required: false, summary: "Its place among the pinned tabs, from 0. Default: last."),
                          .init("folder", required: false, summary: "The folder above the line it goes in, made if needed; empty takes it out. Default: a pinned tab keeps its folder.")],
              symbol: "pin", availableToAgents: false),
        .init(.tabsUnpin, title: "Unpin Tab", summary: "Moves a pinned tab back below the line, as an everyday tab. It stays open.",
              keywords: ["unpin", "pinned", "remove pin"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "pin.slash", availableToAgents: false),
        .init(.tabsCleanUp, title: "Clean Up Tabs",
              summary: "Closes every tab below the line, keeping pinned tabs, favorites and the tabs agents work in. ⌘Z brings them back.",
              keywords: ["clear", "close all", "close unpinned", "tidy", "declutter", "arc"],
              symbol: "sparkles", availableToAgents: false, isDestructive: true),
        .init(.tabsCloseDuplicates, title: "Close Duplicate Tabs",
              summary: "Closes the tabs showing a page another tab already shows, keeping the current one, a pinned one or the one used last. ⌘Z brings them back.",
              keywords: ["duplicates", "same page", "twice", "dedupe", "clean up", "tidy"],
              symbol: "square.on.square.dashed", availableToAgents: false, isDestructive: true),
        // Containers
        .init(.tabsOpenInContainer, title: "Open in New Container",
              summary: "Opens a page in a tab with sign-ins of its own, apart from the rest of the profile, so a second account of the same site fits beside the first. Default: the current page in a new container.",
              keywords: ["container", "account", "sign in", "second account", "isolate", "cookies", "session"],
              arguments: [.init("text", required: false, summary: "An address or a search. Default: the current tab's page."),
                          .init("container", required: false, summary: "A container's id or name, or new. A name nobody has yet makes that container. Default: new.")],
              symbol: "square.stack.3d.up", availableToAgents: false),
        .init(.containersList, title: "List Containers", summary: "The active profile's containers, each with its id, name, color and how many tabs use it.",
              keywords: ["container", "accounts"], symbol: "square.stack.3d.up", showsInCommandBar: false),
        .init(.containersRemove, title: "Remove Container", summary: "Closes a container's tabs and deletes its cookies and website data. The rest of the profile keeps its sign-ins.",
              keywords: ["container", "delete", "sign out"],
              arguments: [.init("container", summary: "The container's id or name.")],
              symbol: "square.stack.3d.up.slash", availableToAgents: false, isDestructive: true),
        // Folders
        .init(.foldersCreate, title: "New Folder", summary: "Adds a folder to the sidebar. With a tab id, puts that tab in it.",
              keywords: ["folder", "group", "organize"],
              arguments: [.init("name", required: false, summary: "The folder's name. Default: \"New Folder\"."),
                          .init("id", required: false, summary: "A tab to put in the new folder."),
                          .init("in", required: false, summary: "A folder to make it inside. Default: the top level.")],
              symbol: "folder.badge.plus", availableToAgents: false),
        .init(.foldersRename, title: "Rename Folder",
              summary: "Renames a sidebar folder. Without a new name, edits it in the sidebar.", keywords: ["folder", "name"],
              arguments: [.init("name", summary: "The folder's name now."), .init("newName", required: false, summary: "Its new name.")],
              symbol: "pencil", showsInCommandBar: false, availableToAgents: false),
        .init(.foldersDelete, title: "Delete Folder",
              summary: "Removes a sidebar folder. Its tabs stay open, one level up.", keywords: ["folder", "remove", "ungroup"],
              arguments: [.init("name", summary: "The folder's name.")],
              symbol: "folder.badge.minus", showsInCommandBar: false, availableToAgents: false),
        .init(.foldersToggle, title: "Collapse or Expand Folder",
              summary: "Hides a sidebar folder's tabs, or shows them again. Click the folder for the same.", keywords: ["folder", "collapse", "expand"],
              arguments: [.init("name", summary: "The folder's name."),
                          .init("collapsed", .boolean, required: false, summary: "true collapses, false expands. Default: the opposite of now.")],
              symbol: "chevron.down", showsInCommandBar: false, availableToAgents: false),
        .init(.foldersMoveToFolder, title: "Move Folder to Folder",
              summary: "Moves a sidebar folder, with its tabs and folders, into another folder, made if it doesn't exist. Without one, to the top level.",
              keywords: ["folder", "nest", "subfolder", "inside", "organize"],
              arguments: [.init("name", summary: "The folder's name."),
                          .init("folder", required: false, summary: "The folder to put it in. Default: the top level.")],
              symbol: "folder", showsInCommandBar: false, availableToAgents: false),
        .init(.foldersPlace, title: "Place Folder in Sidebar",
              summary: "Moves a sidebar folder, with its tabs and folders, to an exact place among the pinned tabs or the tabs below the line. In the sidebar, drag its header.",
              keywords: ["folder", "drag", "drop", "move", "reorder", "pin"],
              arguments: [.init("name", summary: "The folder's name."),
                          .init("section", summary: "\"pinned\" or \"tabs\"."),
                          .init("before", required: false, summary: "The id of the tab it goes before. Default: last."),
                          .init("beforeFolder", required: false, summary: "The folder it goes before, instead of a tab."),
                          .init("folder", required: false, summary: "The folder it goes in. Default: the top level.")],
              symbol: "folder", showsInCommandBar: false, availableToAgents: false),
        .init(.tabsMoveToFolder, title: "Move Tab to Folder",
              summary: "Files a tab in a sidebar folder, made if it doesn't exist. Without a folder, takes it out. In the sidebar, drag it.",
              keywords: ["folder", "group", "organize", "file"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab."),
                          .init("folder", required: false, summary: "The folder's name. Default: out of its folder.")],
              symbol: "folder", showsInCommandBar: false, availableToAgents: false),
        // Tab keys
        .init(.tabsRecentNext, title: "Previous Tab Used",
              summary: "Switches to the tab used before this one. Hold ⌃ and press Tab again to go further back; let go to switch.",
              keywords: ["recent", "last tab", "mru"], symbol: "clock.arrow.circlepath", availableToAgents: false),
        .init(.tabsRecentPrevious, title: "Next Tab Used",
              summary: "Walks the recently used tabs the other way, from the one used longest ago.",
              keywords: ["recent", "mru"], symbol: "clock.arrow.circlepath", availableToAgents: false),
    ]
}
