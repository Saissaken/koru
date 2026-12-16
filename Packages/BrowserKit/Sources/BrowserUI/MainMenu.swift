import AppKit
import BrowserCore

/// The menu bar. Every browser action has a menu item, so every shortcut is discoverable
/// without putting buttons on screen. Items target the first responder (the window controller).
@MainActor
enum MainMenu {
    static func make(appName: String) -> NSMenu {
        let main = NSMenu()
        main.addItem(submenu(appName, [
            item("About \(appName)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            item("Check for Updates…", #selector(BrowserApplication.checkForUpdates(_:))),
            item("Make Koru the Default Browser", #selector(BrowserWindowController.makeDefaultBrowser(_:))),
            .separator(),
            item("Settings…", #selector(BrowserApplication.showSettings(_:)), ","),
            .separator(),
            servicesItem(),
            .separator(),
            item("Hide \(appName)", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Quit \(appName)", #selector(BrowserApplication.quitAfterAsking(_:)), "q"),
        ]))
        main.addItem(submenu("File", [
            item("New Tab", #selector(BrowserWindowController.newTab(_:)), "t"),
            item("New Private Window", #selector(BrowserWindowController.newPrivateWindow(_:)), "n", [.command, .shift]),
            item("Open Location…", #selector(BrowserWindowController.focusAddressBar(_:)), "l"),
            item("Reopen Closed Tab", #selector(BrowserWindowController.reopenClosedTab(_:)), "t", [.command, .shift]),
            item("Add to Favorites", #selector(BrowserWindowController.toggleFavorite(_:)), "d"),
            .separator(),
            item("Save as PDF…", #selector(BrowserWindowController.savePageAsPDF(_:))),
            item("Print…", #selector(BrowserWindowController.printPage(_:)), "p"),
            .separator(),
            item("Close Tab", #selector(BrowserWindowController.closeTab(_:)), "w"),
            item("Close Window", #selector(NSWindow.performClose(_:)), "w", [.command, .shift]),
        ]))
        main.addItem(submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            submenu("Find", [
                item("Find…", #selector(BrowserWindowController.findInPage(_:)), "f"),
                item("Find Next", #selector(BrowserWindowController.findNextInPage(_:)), "g"),
                item("Find Previous", #selector(BrowserWindowController.findPreviousInPage(_:)), "g", [.command, .shift]),
            ]),
        ]))
        main.addItem(submenu("View", [
            item("Toggle Sidebar", #selector(BrowserWindowController.toggleBrowserSidebar(_:)), "s"),
            .separator(),
            item("Downloads", #selector(BrowserWindowController.showDownloads(_:)), "l", [.command, .option]),
            .separator(),
            item("Split View", #selector(BrowserWindowController.openSplitView(_:)), "\\"),
            item("Close Split View", #selector(BrowserWindowController.closeSplitView(_:)), "\\", [.command, .option]),
            item("Focus Other Side", #selector(BrowserWindowController.focusOtherSplitSide(_:)), "\\", [.command, .control]),
            item("Swap Split Sides", #selector(BrowserWindowController.swapSplitView(_:))),
            .separator(),
            item("Reload Page", #selector(BrowserWindowController.reloadPage(_:)), "r"),
            .separator(),
            item("Zoom In", #selector(BrowserWindowController.zoomInPage(_:)), "+"),
            item("Zoom Out", #selector(BrowserWindowController.zoomOutPage(_:)), "-"),
            item("Actual Size", #selector(BrowserWindowController.actualSizePage(_:)), "0"),
            .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ]))
        main.addItem(submenu("History", [
            item("Back", #selector(BrowserWindowController.goBackPage(_:)), "["),
            item("Forward", #selector(BrowserWindowController.goForwardPage(_:)), "]"),
        ]))
        main.addItem(developMenu())
        main.addItem(tabsMenu())
        main.addItem(profilesMenu())
        let window = submenu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
        ])
        NSApp.windowsMenu = window.submenu
        main.addItem(window)
        return main
    }

    /// Like Safari's Develop menu. The Web Inspector is WebKit's own, the same as Safari's.
    private static func developMenu() -> NSMenuItem {
        var identities: [NSMenuItem] = BrowserIdentity.allCases.map { identity in
            let menuItem = item(identity.displayName, #selector(BrowserWindowController.presentAsBrowser(_:)))
            menuItem.representedObject = identity.rawValue
            return menuItem
        }
        identities.append(.separator())
        let reset = item("Default", #selector(BrowserWindowController.presentAsBrowser(_:)))
        reset.representedObject = "default"
        identities.append(reset)
        return submenu("Develop", [
            item("Inspect Element", #selector(BrowserWindowController.inspectPage(_:)), "i", [.command, .option]),
            item("Show JavaScript Console", #selector(BrowserWindowController.showJavaScriptConsole(_:)), "c", [.command, .option]),
            .separator(),
            submenu("User Agent for This Site", identities),
            item("Empty Caches", #selector(BrowserWindowController.emptyCaches(_:)), "e", [.command, .option]),
            item("Reload Page", #selector(BrowserWindowController.reloadPage(_:))),
        ])
    }

    private static func tabsMenu() -> NSMenuItem {
        var items: [NSMenuItem] = [
            item("Next Tab", #selector(BrowserWindowController.selectNextTab(_:)), "\t", [.control]),
            item("Previous Tab", #selector(BrowserWindowController.selectPreviousTab(_:)), "\t", [.control, .shift]),
            item("Next Tab", #selector(BrowserWindowController.selectNextTab(_:)), "}", [.command], alternate: true),
            item("Previous Tab", #selector(BrowserWindowController.selectPreviousTab(_:)), "{", [.command], alternate: true),
            .separator(),
        ]
        for position in 0..<9 {
            let title = position == 8 ? String(localized: "Last Tab") : String(localized: "Tab \(position + 1)")
            let menuItem = item(title, #selector(BrowserWindowController.selectTabByPosition(_:)), "\(position + 1)")
            menuItem.tag = position
            items.append(menuItem)
        }
        return submenu("Tabs", items)
    }

    private static func profilesMenu() -> NSMenuItem {
        var items: [NSMenuItem] = [
            item("New Profile", #selector(BrowserWindowController.newProfile(_:)), "n", [.command, .shift, .option]),
            item("Export Profile…", #selector(BrowserWindowController.exportProfile(_:))),
            item("Import Profile…", #selector(BrowserWindowController.importProfile(_:))),
            .separator(),
        ]
        for position in 0..<9 {
            let menuItem = item("Profile \(position + 1)", #selector(BrowserWindowController.switchProfileByPosition(_:)), "\(position + 1)", [.control])
            menuItem.tag = position
            items.append(menuItem)
        }
        return submenu("Profiles", items)
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu(title: String(localized: String.LocalizationValue(title)))
        items.forEach(menu.addItem)
        let holder = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        holder.submenu = menu
        return holder
    }

    private static func item(
        _ title: String,
        _ action: Selector,
        _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = [.command],
        alternate: Bool = false
    ) -> NSMenuItem {
        let menuItem = NSMenuItem(title: String(localized: String.LocalizationValue(title)), action: action, keyEquivalent: key)
        menuItem.keyEquivalentModifierMask = modifiers
        if alternate { menuItem.isHidden = true; menuItem.allowsKeyEquivalentWhenHidden = true }
        return menuItem
    }

    private static func servicesItem() -> NSMenuItem {
        let services = NSMenu(title: String(localized: "Services"))
        NSApp.servicesMenu = services
        let holder = NSMenuItem(title: services.title, action: nil, keyEquivalent: "")
        holder.submenu = services
        return holder
    }
}
