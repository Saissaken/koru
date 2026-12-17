import BrowserCore
import Foundation

/// Search shortcuts: "yt cats" in ⌘T searches YouTube. `searchShortcuts.*` commands and Settings › General.
extension BrowserModel {
    func runSearchShortcut(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        switch invocation.id {
        case .searchShortcutsAdd:
            return try await addSearchShortcut(invocation, from: source)
        case .searchShortcutsRemove:
            let keyword = invocation.string("keyword") ?? ""
            // One from Settings is removed there; otherwise a site ⌘T learned is forgotten.
            let removed: SearchShortcut
            if let own = settings.searchShortcuts.shortcut(keyword) {
                removed = own
                settings.searchShortcuts.remove(own.keyword)
            } else if let learned = activeSearchShortcuts.shortcut(keyword), session.forgetSiteSearch(learned.keyword) {
                removed = learned
            } else {
                throw CommandError.invalidValue("search shortcut keyword", keyword)
            }
            return CommandResult(String(localized: "Removed the search shortcut \(removed.keyword) for \(removed.name)."))
        case .searchShortcutsList:
            return try .json(activeSearchShortcuts.all)
        default:
            throw CommandError.unavailable("\(invocation.id) isn't a search shortcut command.")
        }
    }

    private func addSearchShortcut(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        let keyword = invocation.string("keyword") ?? ""
        let template = invocation.string("url") ?? ""
        // From ⌘T or a menu, with nothing to add yet: show the list and its form.
        if keyword.isEmpty, template.isEmpty, !source.isAgent {
            return try await run(CommandInvocation(.settingsOpen, ["pane": .string(SettingsPane.general.rawValue)]))
        }
        let name = invocation.string("name").flatMap { $0.isEmpty ? nil : $0 } ?? Self.siteName(of: template)
        let shortcut: SearchShortcut
        do {
            shortcut = try SearchShortcut.make(keyword: keyword, name: name, template: template)
        } catch let problem as SearchShortcut.Problem {
            switch problem {
            case .keyword: throw CommandError.invalidValue("keyword (one word, like yt)", keyword)
            case .name: throw CommandError.invalidValue("name", name)
            case .template: throw CommandError.invalidValue("search address (https://… with %s)", template)
            }
        }
        settings.searchShortcuts.add(shortcut)
        return CommandResult(String(localized: "Type \"\(shortcut.keyword) \" and a search in ⌘T to search \(shortcut.name)."))
    }

    /// "example.com" for https://www.example.com/search?q=%s: the name when none is given.
    static func siteName(of template: String) -> String {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host = URLComponents(string: trimmed.replacingOccurrences(of: SearchShortcut.placeholder, with: "x"))?.host else { return "" }
        return HostName.withoutWWW(host)
    }

    /// ⌘T entries for `searchShortcuts.remove`: "Remove Search Shortcut yt (YouTube)".
    var searchShortcutChoices: [CommandChoice] {
        activeSearchShortcuts.all.map { shortcut in
            CommandChoice(.string(shortcut.keyword), title: String(localized: "Remove Search Shortcut \(shortcut.keyword) (\(shortcut.name))"),
                          keywords: [shortcut.keyword, shortcut.name])
        }
    }

    /// Settings' shortcuts, then the sites ⌘T learned in this profile. Only Tab and the
    /// `searchShortcuts` commands use the learned ones: "amazon desk lamp" stays a plain search.
    var activeSearchShortcuts: SearchShortcutSettings {
        let own = settings.searchShortcuts
        let learned = session.siteSearches
        if let cached = mergedSearchShortcuts, cached.settings == own, cached.learned == learned { return cached.merged }
        let merged = own.including(learned)
        mergedSearchShortcuts = (own, learned, merged)
        return merged
    }

    /// The site Tab searches in ⌘T for what's typed ("amazon", "yt", "etsy.com"), if any.
    public func tabSearchTarget(for text: String) -> SearchShortcut? {
        activeSearchShortcuts.tabTarget(for: text)
    }
}

extension BrowserModel {
    static let searchShortcutCommands = [
        CommandRunner([.searchShortcutsAdd, .searchShortcutsRemove, .searchShortcutsList]) { model, invocation, source in try await model.runSearchShortcut(invocation, from: source) },
    ]
}
