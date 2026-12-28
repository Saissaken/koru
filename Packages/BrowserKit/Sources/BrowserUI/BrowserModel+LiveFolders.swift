import AppKit
import BrowserCore
import Foundation

/// Live folders: `folders.createLive` and `folders.refresh`, and the check every 30 minutes. The
/// rules live in `LiveFolders.swift` (BrowserCore); this downloads the source and opens or closes
/// the folder's tabs. New tabs sleep until you open one, so a full folder costs no memory.
extension BrowserModel {
    /// Folders being checked now, by profile and name, so two checks never open the same items twice.
    @MainActor private static var liveFoldersChecking = Set<String>()

    /// Checks the profiles' live folders when they're due: a minute after launch, then every 5
    /// minutes looks for folders whose 30 minutes are up.
    func startLiveFolders() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(60), tolerance: .seconds(15))
            while !Task.isCancelled {
                guard let sessions = self?.profileStore.sessions.values else { return }
                for session in sessions {
                    await self?.refreshLiveFolders(in: session)
                }
                try? await Task.sleep(for: .seconds(300), tolerance: .seconds(60))
            }
        }
    }

    func runLiveFolderCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        guard !isPrivate else { throw CommandError.unavailable("Live folders aren't kept in a private window.") }
        switch invocation.id {
        case .foldersCreateLive:
            var invocation = invocation
            if invocation.string("github") == nil, invocation.string("feed") == nil {
                guard let asked = try await askForLiveSource() else { return CommandResult(String(localized: "Cancelled.")) }
                invocation.arguments.merge(asked) { _, typed in typed }
            }
            let source = try liveSource(invocation)
            // A typo in the login or the address is said now, before a folder exists.
            let items: [LiveItem]
            do {
                items = try await LiveFolderDownload.items(for: source)
            } catch let error as CommandError {
                throw error
            } catch is FeedParser.Failure {
                throw CommandError.unavailable("\(source.requestURL.absoluteString) isn't an RSS or Atom feed.")
            } catch {
                throw CommandError.unavailable("Couldn't read \(source.requestURL.absoluteString): \(error.localizedDescription)")
            }
            let target = session
            let name = target.editTabs { $0.createLiveFolder(named: invocation.string("name"), source: source) }
            let opened = applyLiveItems(items, to: name, source: source, in: target)
            return CommandResult(String(localized: "\(name): \(opened) items."))
        case .foldersRefresh:
            let name = invocation.string("name")
            if let name, tabs.folder(named: name)?.live == nil { throw CommandError.invalidValue("live folder name", name) }
            guard !tabs.liveFolders.isEmpty else { throw CommandError.unavailable("There are no live folders. Make one with folders.createLive.") }
            let report = await refreshLiveFolders(in: session, only: name, force: true)
            if !report.failed.isEmpty {
                throw CommandError.unavailable("Couldn't check \(report.failed.joined(separator: ", ")). Koru tries again later.")
            }
            return CommandResult(report.opened == 1 ? String(localized: "1 new item.") : String(localized: "\(report.opened) new items."))
        default:
            return CommandResult()
        }
    }

    /// Checks a profile's live folders: the due ones, or all of them (or `only` that one) with
    /// `force`. Returns how many tabs opened and which folders couldn't be read.
    @discardableResult
    func refreshLiveFolders(in target: ProfileSession, only name: String? = nil, force: Bool = false) async -> (opened: Int, failed: [String]) {
        guard !target.isEphemeral else { return (0, []) }
        let now = Date()
        let folders = target.tabs.liveFolders.filter { folder in
            (name == nil || folder.name == name) && (force || folder.live?.isDue(at: now) == true)
        }
        var opened = 0
        var failed: [String] = []
        for folder in folders {
            guard let source = folder.live?.source else { continue }
            let key = "\(target.profileID)/\(folder.name)"
            guard Self.liveFoldersChecking.insert(key).inserted else { continue }
            defer { Self.liveFoldersChecking.remove(key) }
            do {
                let items = try await LiveFolderDownload.items(for: source)
                opened += applyLiveItems(items, to: folder.name, source: source, in: target)
            } catch {
                target.editTabs { _ = $0.updateLiveFolder(folder.name) { $0.failed(at: Date()) } }
                failed.append(folder.name)
            }
        }
        return (opened, failed)
    }

    /// Opens tabs for new items, asleep, at the end of the folder, and closes those of items
    /// that left the source. The tab on screen is never closed. Returns how many opened.
    private func applyLiveItems(_ items: [LiveItem], to name: String, source: LiveFolderSource, in target: ProfileSession) -> Int {
        // Renamed, deleted or pointed elsewhere while downloading: this answer is for nothing now.
        guard target.tabs.folder(named: name)?.live?.source == source else { return 0 }
        var changes = LiveFolder.Changes()
        target.editTabs { list in
            let current = list.tabsFiled(in: name)
            _ = list.updateLiveFolder(name) { changes = $0.update(with: items, tabs: current, at: Date()) }
            for item in changes.open {
                let id = list.open(Tab(url: item.url, title: item.title), selecting: false)
                list.moveTab(id, toFolder: name)
            }
        }
        for id in changes.close where id != target.tabs.selectedID {
            if target === session { close(id, undoable: false) } else { _ = target.close(id) }
        }
        return changes.open.count
    }

    private func liveSource(_ invocation: CommandInvocation) throws -> LiveFolderSource {
        if let typed = invocation.string("github") {
            guard let login = LiveFolderSource.githubLogin(typed) else { throw CommandError.invalidValue("GitHub login", typed) }
            guard let list = invocation.string("list") else { return .github(login: login, query: .pullRequests) }
            guard let query = LiveFolderSource.GitHubQuery(typed: list) else { throw CommandError.invalidValue("list", list) }
            return .github(login: login, query: query)
        }
        let typed = invocation.string("feed") ?? ""
        guard let url = LiveFolderSource.feedURL(typed) else { throw CommandError.invalidValue("feed address", typed) }
        return .feed(url)
    }

    /// New Live Folder from ⌘T or a menu: what to list, and the login or address. Nil when cancelled.
    private func askForLiveSource() async throws -> [String: CommandValue]? {
        let choices: [(title: String, list: LiveFolderSource.GitHubQuery?)] = [
            (String(localized: "GitHub: My Pull Requests"), .pullRequests),
            (String(localized: "GitHub: Review Requests"), .reviewRequests),
            (String(localized: "GitHub: Issues Assigned to Me"), .issues),
            (String(localized: "RSS or Atom Feed"), nil),
        ]
        let alert = NSAlert()
        alert.messageText = String(localized: "New Live Folder")
        alert.informativeText = String(localized: "The folder fills itself and checks again every 30 minutes. For GitHub, type your login: Koru reads GitHub's public search, with no token. For a feed, type its address.")
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 32, width: 280, height: 26), pullsDown: false)
        picker.addItems(withTitles: choices.map(\.title))
        picker.setAccessibilityLabel(String(localized: "Source"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = String(localized: "GitHub login or feed address")
        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 58))
        accessory.addSubview(picker)
        accessory.addSubview(field)
        alert.accessoryView = accessory
        alert.addButton(withTitle: String(localized: "Create"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        commandBar = nil
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window = NSApp.keyWindow { await alert.beginSheetModal(for: window) } else { alert.runModal() }
        guard response == .alertFirstButtonReturn, choices.indices.contains(picker.indexOfSelectedItem) else { return nil }
        let typed = CommandValue.string(field.stringValue)
        guard let list = choices[picker.indexOfSelectedItem].list else { return ["feed": typed] }
        return ["github": typed, "list": .string(list.rawValue)]
    }
}

/// Downloads a live folder's source without cookies or cache: the request carries nothing of yours
/// but the login or address you typed.
private enum LiveFolderDownload {
    /// Larger answers aren't a feed worth reading.
    static let maxBytes = 5_000_000

    static let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration)
    }()

    static func items(for source: LiveFolderSource) async throws -> [LiveItem] {
        var request = URLRequest(url: source.requestURL)
        if case .github = source { request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept") }
        let (bytes, response) = try await urlSession.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw CommandError.unavailable(code == 403 || code == 429 ? "GitHub asks to wait a little (rate limit)." : "The server answered \(code).")
        }
        // Read only as far as the limit: a server that never stops sending can't fill the memory (NAV4-3).
        let tooLarge = CommandError.unavailable("The answer is too large to be a feed.")
        guard http.expectedContentLength <= Int64(maxBytes) else { throw tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maxBytes else { throw tooLarge }
            data.append(byte)
        }
        return try source.items(from: data)
    }
}

extension BrowserModel {
    static let liveFolderCommands = [
        CommandRunner([.foldersCreateLive, .foldersRefresh]) { model, invocation, _ in try await model.runLiveFolderCommand(invocation) },
    ]
}
