import AppKit
import BrowserCore

/// The menu bar. Every browser action has a menu item, so every shortcut is discoverable
/// without putting buttons on screen. Items target the first responder (the window controller).
/// A command's item shows its first key from `Shortcuts`; `apply(_:to:)` updates them when keys change.
@MainActor
enum MainMenu {
    static func make(appName: String) -> NSMenu {
        let main = NSMenu()
        main.addItem(submenu(verbatim(appName), [
            item("About \(appName)", #selector(BrowserApplication.showAboutPanel(_:))),
            command("Check for Updates…", #selector(BrowserApplication.checkForUpdates(_:)), .updatesCheck),
            command("Make Koru the Default Browser", #selector(BrowserWindowController.makeDefaultBrowser(_:)), .appMakeDefaultBrowser),
            .separator(),
            command("Settings…", #selector(BrowserApplication.showSettings(_:)), .settingsOpen),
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
            command("New Tab", #selector(BrowserWindowController.newTab(_:)), .tabsNew),
            command("New Window", #selector(BrowserApplication.newWindow(_:)), .windowNew),
            command("New Private Window", #selector(BrowserWindowController.newPrivateWindow(_:)), .privateOpen),
            command("Open Location…", #selector(BrowserWindowController.focusAddressBar(_:)), .tabsEditAddress),
            command("Add to Favorites", #selector(BrowserWindowController.toggleFavorite(_:)), .favoritesToggle),
            .separator(),
            command("Share…", #selector(BrowserWindowController.sharePage(_:)), .pageShare),
            command("Save as PDF…", #selector(BrowserWindowController.savePageAsPDF(_:)), .pageSavePDF),
            command("Print…", #selector(BrowserWindowController.printPage(_:)), .pagePrint),
            .separator(),
            command("Close Tab", #selector(BrowserWindowController.closeTab(_:)), .tabsClose),
            item("Close Window", #selector(NSWindow.performClose(_:)), "w", [.command, .shift]),
        ]))
        main.addItem(submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            command("Paste and Go", #selector(BrowserWindowController.pasteAndGo(_:)), .tabsPasteAndGo),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
            command("Fill Form from My Card", #selector(BrowserWindowController.fillFromContacts(_:)), .autofillFromContacts),
            .separator(),
            submenu("Find", [
                command("Find…", #selector(BrowserWindowController.findInPage(_:)), .pageFindText),
                command("Find Next", #selector(BrowserWindowController.findNextInPage(_:)), .pageFindNext),
                command("Find Previous", #selector(BrowserWindowController.findPreviousInPage(_:)), .pageFindPrevious),
            ]),
            spellingMenu(),
        ]))
        main.addItem(submenu("View", [
            command("Toggle Sidebar", #selector(BrowserWindowController.toggleBrowserSidebar(_:)), .sidebarToggle),
            .separator(),
            command("Downloads", #selector(BrowserWindowController.showDownloads(_:)), .downloadsShow),
            .separator(),
            command("Take Screenshot", #selector(BrowserWindowController.takeScreenshot(_:)), .screenshotCapture),
            command("Copy Screenshot of Full Page", #selector(BrowserWindowController.copyFullPageScreenshot(_:)), .screenshotCopyPage),
            .separator(),
            command("Split View", #selector(BrowserWindowController.openSplitView(_:)), .splitOpen),
            command("Add to Split View", #selector(BrowserWindowController.addToSplitView(_:)), .splitAdd),
            command("Close Split View", #selector(BrowserWindowController.closeSplitView(_:)), .splitClose),
            command("Focus Other Side", #selector(BrowserWindowController.focusOtherSplitSide(_:)), .splitFocusOther),
            command("Swap Split Sides", #selector(BrowserWindowController.swapSplitView(_:)), .splitSwap),
            .separator(),
            command("Reload Page", #selector(BrowserWindowController.reloadPage(_:)), .pageReload),
            command("Stop Loading", #selector(BrowserWindowController.stopLoadingPage(_:)), .pageStop),
            command("Reader Mode", #selector(BrowserWindowController.toggleReaderMode(_:)), .readerToggle),
            command("Picture in Picture", #selector(BrowserWindowController.togglePictureInPicture(_:)), .mediaPictureInPicture),
            submenu("Video Speed", [
                command("Faster", #selector(BrowserWindowController.speedUpVideo(_:)), .mediaSpeedUp),
                command("Slower", #selector(BrowserWindowController.slowDownVideo(_:)), .mediaSlowDown),
                command("Normal Speed", #selector(BrowserWindowController.resetVideoSpeed(_:)), .mediaResetSpeed),
            ]),
            .separator(),
            command("Zoom In", #selector(BrowserWindowController.zoomInPage(_:)), .pageZoomIn),
            command("Zoom Out", #selector(BrowserWindowController.zoomOutPage(_:)), .pageZoomOut),
            command("Actual Size", #selector(BrowserWindowController.actualSizePage(_:)), .pageActualSize),
            .separator(),
            command("Site Information", #selector(BrowserWindowController.showSiteInformation(_:)), .siteInfo),
            command("Dark Mode for This Site", #selector(BrowserWindowController.toggleDarkModeForSite(_:)), .darkPagesToggleForSite),
            command("Hide an Element…", #selector(BrowserWindowController.hideElement(_:)), .pageHideElement),
            .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ]))
        main.addItem(submenu("History", [
            command("Back", #selector(BrowserWindowController.goBackPage(_:)), .pageBack),
            command("Forward", #selector(BrowserWindowController.goForwardPage(_:)), .pageForward),
            .separator(),
            command("Reopen Closed Tab", #selector(BrowserWindowController.reopenClosedTab(_:)), .tabsReopen),
            command("Show Library", #selector(BrowserWindowController.showLibrary(_:)), .libraryShow),
            .separator(),
            command("Clear History…", #selector(BrowserWindowController.clearHistory(_:)), .historyClear),
        ]))
        main.addItem(developMenu())
        main.addItem(tabsMenu())
        main.addItem(profilesMenu())
        let window = submenu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            .separator(),
            command("Task Manager", #selector(BrowserWindowController.showTaskManager(_:)), .tabsTaskManager),
            .separator(),
            item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))),
        ])
        NSApp.windowsMenu = window.submenu
        main.addItem(window)
        let help = submenu("Help", [
            // Opens the command bar, as New Tab does. No key here: ⌘T stays on New Tab.
            item("Search Commands…", #selector(BrowserWindowController.newTab(_:))),
            .separator(),
            command("Send Feedback…", #selector(BrowserWindowController.sendFeedback(_:)), .appFeedback),
            command("What's New", #selector(BrowserWindowController.showReleaseNotes(_:)), .appWhatsNew),
        ])
        NSApp.helpMenu = help.submenu
        main.addItem(help)
        return main
    }

    /// Like Safari's Develop menu. The Web Inspector is WebKit's own, the same as Safari's.
    /// Edit › Spelling and Grammar. Each item sends the standard action to whatever you're typing
    /// in (the page or a text field), which checks the toggles, as in Safari.
    private static func spellingMenu() -> NSMenuItem {
        submenu("Spelling and Grammar", [
            command("Show Spelling and Grammar", Selector(("showGuessPanel:")), .spellingShowPanel),
            command("Check Document Now", Selector(("checkSpelling:")), .spellingCheckNow),
            .separator(),
            command("Check Spelling While Typing", Selector(("toggleContinuousSpellChecking:")), .spellingWhileTyping),
            command("Check Grammar With Spelling", Selector(("toggleGrammarChecking:")), .spellingGrammar),
            command("Correct Spelling Automatically", Selector(("toggleAutomaticSpellingCorrection:")), .spellingAutocorrect),
        ])
    }

    private static func developMenu() -> NSMenuItem {
        var identities: [NSMenuItem] = BrowserIdentity.allCases.map { identity in
            let menuItem = item(verbatim(identity.displayName), #selector(BrowserWindowController.presentAsBrowser(_:)))
            menuItem.representedObject = identity.rawValue
            return menuItem
        }
        identities.append(.separator())
        let reset = item("Default", #selector(BrowserWindowController.presentAsBrowser(_:)))
        reset.representedObject = "default"
        identities.append(reset)
        return submenu("Develop", [
            command("Inspect Element", #selector(BrowserWindowController.inspectPage(_:)), .pageInspect),
            command("Show JavaScript Console", #selector(BrowserWindowController.showJavaScriptConsole(_:)), .devShowConsole),
            command("Responsive Design Mode", #selector(BrowserWindowController.toggleResponsive(_:)), .devResponsive),
            .separator(),
            submenu("User Agent for This Site", identities),
            command("Empty Caches", #selector(BrowserWindowController.emptyCaches(_:)), .devEmptyCaches),
            command("Disable Caches", #selector(BrowserWindowController.disableCaches(_:)), .devDisableCaches),
            // No key here: View > Reload Page shows ⌘R.
            item("Reload Page", #selector(BrowserWindowController.reloadPage(_:))),
        ])
    }

    private static func tabsMenu() -> NSMenuItem {
        var items: [NSMenuItem] = [
            command("Next Tab", #selector(BrowserWindowController.selectNextTab(_:)), .tabsNext),
            command("Previous Tab", #selector(BrowserWindowController.selectPreviousTab(_:)), .tabsPrevious),
            command("Previous Tab Used", #selector(BrowserWindowController.selectRecentTab(_:)), .tabsRecentNext),
            command("Next Tab Used", #selector(BrowserWindowController.selectRecentTabReversed(_:)), .tabsRecentPrevious),
            .separator(),
            command("Copy Link", #selector(BrowserWindowController.copyLink(_:)), .tabsCopyLink),
            .separator(),
        ]
        for position in 0..<9 {
            let title: LocalizedStringResource = position == 8 ? "Last Tab" : "Tab \(position + 1)"
            let menuItem = command(title, #selector(BrowserWindowController.selectTabByPosition(_:)), .tabsSelectPosition,
                                   ["position": .integer(position + 1)])
            menuItem.tag = position
            items.append(menuItem)
        }
        return submenu("Tabs", items)
    }

    private static func profilesMenu() -> NSMenuItem {
        var items: [NSMenuItem] = [
            command("New Profile", #selector(BrowserWindowController.newProfile(_:)), .profilesNew),
            command("Export Profile…", #selector(BrowserWindowController.exportProfile(_:)), .profilesExport),
            command("Import Profile…", #selector(BrowserWindowController.importProfile(_:)), .profilesImport),
            .separator(),
            command("Next Profile", #selector(BrowserWindowController.nextProfile(_:)), .profilesNext),
            command("Previous Profile", #selector(BrowserWindowController.previousProfile(_:)), .profilesPrevious),
        ]
        for position in 0..<9 {
            let menuItem = command("Profile \(position + 1)", #selector(BrowserWindowController.switchProfileByPosition(_:)), .profilesSwitchPosition,
                                   ["position": .integer(position + 1)])
            menuItem.tag = position
            items.append(menuItem)
        }
        return submenu("Profiles", items)
    }

    /// Shows each command's first key on its menu item.
    static func apply(_ shortcuts: Shortcuts, to menu: NSMenu?) {
        for menuItem in menu?.items ?? [] {
            if let invocation = menuItem.representedObject as? CommandInvocation {
                let chord = shortcuts.chords(for: invocation).first
                menuItem.keyEquivalent = chord?.menuKeyEquivalent ?? ""
                menuItem.keyEquivalentModifierMask = chord?.menuModifiers ?? []
            }
            apply(shortcuts, to: menuItem.submenu)
        }
    }

    /// An item that runs a command. Its key comes from `apply(_:to:)`.
    private static func command(_ title: LocalizedStringResource, _ action: Selector, _ id: CommandID, _ arguments: [String: CommandValue] = [:]) -> NSMenuItem {
        let menuItem = item(title, action)
        menuItem.representedObject = CommandInvocation(id, arguments)
        return menuItem
    }

    private static func submenu(_ title: LocalizedStringResource, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu(title: String(localized: title))
        items.forEach(menu.addItem)
        let holder = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        holder.submenu = menu
        return holder
    }

    private static func item(
        _ title: LocalizedStringResource,
        _ action: Selector,
        _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = [.command]
    ) -> NSMenuItem {
        let menuItem = NSMenuItem(title: String(localized: title), action: action, keyEquivalent: key)
        menuItem.keyEquivalentModifierMask = modifiers
        return menuItem
    }

    /// A title that isn't translated, such as the app's or another browser's name.
    private static func verbatim(_ text: String) -> LocalizedStringResource {
        LocalizedStringResource(stringLiteral: text)
    }

    private static func servicesItem() -> NSMenuItem {
        let services = NSMenu(title: String(localized: "Services"))
        NSApp.servicesMenu = services
        let holder = NSMenuItem(title: services.title, action: nil, keyEquivalent: "")
        holder.submenu = services
        return holder
    }
}
