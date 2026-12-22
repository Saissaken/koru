import BrowserCore
import Foundation

/// Several sidebar tabs at once: ⌘-click and ⇧-click pick them (`tabs.select` with `add` or
/// `range`), then they close or move together. The rules live in `TabSelection` (BrowserCore).
/// One tab moves to another profile with `tabs.moveToProfile`, as when it's dragged onto its icon.
extension BrowserModel {
    func runTabSelection(_ invocation: CommandInvocation, from source: CommandSource) throws -> CommandResult {
        switch invocation.id {
        case .tabsSelect:
            let context = commandContext(for: source)
            let id = try commandNamedTab(invocation.string("id"), context)
            if let agentID = context.agent {
                // An agent moves its own focus; the user's view follows only in Follow mode.
                agentFocus(id, as: agentID)
                return try .json(tabInfos(of: agentSession).first { $0.id == id })
            }
            if invocation.boolean("range") == true {
                session.tabSelection.extend(to: id, current: tabs.selectedID, in: sidebarTabIDs)
            } else if invocation.boolean("add") == true {
                session.tabSelection.toggle(id, current: tabs.selectedID)
            } else {
                select(id)
            }
        case .tabsCloseSelected:
            let result = closeTabs(try pickedTabs())
            session.tabSelection.clear()
            return result
        case .tabsMoveSelected:
            return try movePickedTabs(invocation)
        case .tabsMoveToProfile:
            // One tab, like one dragged onto a profile's icon; the picked tabs stay picked.
            let id = try invocation.string("id").map(tabID) ?? requireSelected()
            guard let key = invocation.string("profile") else { throw CommandError.missingArgument("profile") }
            return try move([id], toProfile: key)
        default:
            break
        }
        return CommandResult()
    }

    /// The tabs a row's menu item acts on: every picked tab when the row is one of them.
    func menuTargets(for id: Tab.ID) -> [Tab.ID] {
        session.tabSelection.targets(for: id, in: session.listedTabs.map(\.id))
    }

    /// The picked tabs, top to bottom in the sidebar, folded folders included.
    private func pickedTabs() throws -> [Tab.ID] {
        let ids = session.tabSelection.ids(in: session.listedTabs.map(\.id))
        guard !ids.isEmpty else { throw CommandError.unavailable("No tabs are selected. ⌘-click or ⇧-click tabs in the sidebar.") }
        return ids
    }

    private func movePickedTabs(_ invocation: CommandInvocation) throws -> CommandResult {
        let ids = try pickedTabs()
        if let key = invocation.string("profile") {
            let result = try move(ids, toProfile: key)
            session.tabSelection.clear()
            return result
        }
        guard let folder = invocation.string("folder") else { throw CommandError.missingArgument("folder") }
        session.editTabs { list in
            for id in ids { list.moveTab(id, toFolder: folder.isEmpty ? nil : folder) }
        }
        session.tabSelection.clear()
        return CommandResult(String(localized: "Moved \(ids.count) tabs."))
    }

    /// Opens the pages again in another profile, with its own sign-ins, and closes them here.
    /// ⇧⌘T in this profile still brings them back.
    /// `selecting`: the last tab moved becomes the profile's selected tab, as when it goes to another window.
    func move(_ ids: [Tab.ID], toProfile key: String, selecting: Bool = false) throws -> CommandResult {
        guard !isPrivate else { throw CommandError.unavailable("Private tabs stay in the private window.") }
        guard let profile = profiles.find(key) else { throw CommandError.invalidValue("profile", key) }
        let source = session
        guard profile.id != source.profileID else { throw CommandError.unavailable("The tabs are already in this profile.") }
        let target = session(for: profile.id)
        for id in ids {
            guard let tab = source.tabs.tab(id) else { continue }
            target.editTabs { $0.open(tab.movedToAnotherProfile(), selecting: selecting) }
            if let card = featureCard, card.tabID == id { card.onClose?() }
            _ = source.close(id)
        }
        let message = ids.count == 1 ? String(localized: "Moved the tab to \(profile.name).")
            : String(localized: "Moved \(ids.count) tabs to \(profile.name).")
        showToast(message, symbol: "person.crop.circle")
        return CommandResult(message)
    }
}

extension BrowserModel {
    static let tabSelectionCommands = [
        CommandRunner([.tabsSelect, .tabsCloseSelected, .tabsMoveSelected, .tabsMoveToProfile]) { model, invocation, source in
            try model.runTabSelection(invocation, from: source)
        },
    ]
}
