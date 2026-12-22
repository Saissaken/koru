import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Moving from Arc, Chrome, Safari or another Chromium browser: `import.sources`, `import.arc`,
/// `import.chrome`, `import.safari`, `import.fromBrowser`, and the card in the sidebar that offers them. Each space or profile of the
/// other browser becomes a Koru profile; its files are written before Koru opens it.
extension BrowserModel {
    func runImportCommand(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        let browser: ImportSource
        switch invocation.id {
        case .importArc, .importArcFolders: browser = .arc
        case .importChrome: browser = .chrome
        case .importSafari: browser = .safari
        case .importFromBrowser:
            let raw = invocation.string("browser") ?? ""
            guard let named = ImportSource(argument: raw) else {
                throw CommandError.invalidValue(ImportSource.allCases.map(\.rawValue).joined(separator: ", "), raw)
            }
            browser = named
        default:
            let sources = await Self.importSources()
            return try .json(sources)
        }
        var mapping: SpaceMapping = invocation.id == .importArcFolders ? .folders : .profiles
        if let raw = invocation.string("spacesAs") {
            guard let value = SpaceMapping(rawValue: raw.lowercased()) else { throw CommandError.invalidValue("spacesAs", raw) }
            mapping = value
        }
        let summary = try await importBrowser(browser, spaces: mapping, signIns: invocation.boolean("signIns") ?? true,
                                              onScreen: !source.isAgent)
        return CommandResult(summary)
    }

    static func importSources() async -> [ImportSourceInfo] {
        await Task.detached(priority: .userInitiated) { BrowserDataReader.sources() }.value
    }

    private var importOfferStore: JSONFileStore<ImportOfferState> {
        JSONFileStore(url: directory.appendingPathComponent("ImportOffer.json"))
    }

    // MARK: The sidebar card

    /// Called at launch: offers the browsers found on this Mac until you import or close the card.
    public func offerImport() {
        Task.detached(priority: .utility) { BrowserDataReader.removeLeftovers() }
        let state = importOfferStore.load(with: .shared) ?? ImportOfferState()
        guard !state.dismissed else { return }
        Task {
            importOffer = state.offer(from: await Self.importSources())
        }
    }

    public func dismissImportOffer() {
        importOffer = []
        var state = importOfferStore.load(with: .shared) ?? ImportOfferState()
        state.dismissed = true
        importOfferStore.save(state, with: .shared)
    }

    /// The card's buttons: the same command as ⌘T, with the outcome shown in a toast.
    public func importFromCard(_ source: ImportSource) {
        let invocation = switch source {
        case .arc: CommandInvocation(.importArc)
        case .chrome: CommandInvocation(.importChrome)
        case .safari: CommandInvocation(.importSafari)
        case .dia, .brave, .edge, .vivaldi, .firefox, .zen, .orion: CommandInvocation(.importFromBrowser, ["browser": .string(source.rawValue)])
        }
        Task {
            do {
                try await run(invocation)
            } catch {
                showToast(String(describing: error), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    // MARK: Importing

    /// Reads the browser, writes one Koru profile per space or profile, then adds the sign-ins.
    /// On screen, Koru switches to the first new profile and drops an untouched empty one.
    func importBrowser(_ browser: ImportSource, spaces mapping: SpaceMapping, signIns: Bool, onScreen: Bool) async throws -> String {
        guard !isImporting else { throw CommandError.unavailable("An import is already running.") }
        isImporting = true
        defer { isImporting = false }
        let data: ImportedBrowser
        do {
            data = try await Task.detached(priority: .userInitiated) { try BrowserDataReader.read(browser) }.value
        } catch {
            if onScreen, case BrowserDataReader.Failure.needsFullDiskAccess = error { openFullDiskAccessSettings() }
            throw CommandError.unavailable(String(describing: error))
        }
        let replaced = onScreen && profiles.profiles.count == 1
            && BrowserImport.isUntouched(tabs: session.tabs, library: session.library, history: session.loadedHistory()) ? activeProfile : nil
        var names = Set(profiles.profiles.map(\.name))
        if let replaced { names.remove(replaced.name) }
        let plan = BrowserImport.plan(data, spaces: mapping, existingNames: names)
        guard !plan.profiles.isEmpty else { throw CommandError.unavailable("\(browser.displayName) has nothing to import.") }

        var created: [(profile: Profile, plan: PlannedProfile)] = []
        for planned in plan.profiles {
            let profile = Profile(name: planned.name, symbol: planned.symbol)
            let folder = profileStore.folder(of: profile.id)
            try JSONFileStore<TabList>(url: folder.appendingPathComponent("Session.json")).save(planned.tabs)
            try JSONFileStore<ProfileLibrary>(url: folder.appendingPathComponent("Library.json")).save(planned.library)
            try JSONFileStore<BrowsingHistory>(url: folder.appendingPathComponent("History.json")).save(planned.history)
            profileStore.profiles.add(profile, activate: false)
            created.append((profile, planned))
        }

        var sites: Int?
        var note = ""
        if signIns {
            do {
                sites = try await importSignIns(browser, into: created)
            } catch {
                note = " Sign-ins weren't brought over: \(error)"
            }
        }
        markImported(browser)
        if onScreen, let first = created.first {
            switchProfile(to: first.profile.id)
            if let replaced { await deleteProfile(replaced.id) }
            showToast(String(localized: "Imported from \(browser.displayName)"), symbol: "square.and.arrow.down")
        }
        return plan.summary(signInSites: sites) + note
    }

    /// Copies each source profile's cookies into the Koru profiles made from it. Returns the
    /// number of sites. macOS asks once for the browser's Keychain item.
    private func importSignIns(_ browser: ImportSource, into created: [(profile: Profile, plan: PlannedProfile)]) async throws -> Int {
        let folders = Array(Set(created.map(\.plan.sourceFolder))).sorted()
        let cookies = try await Task.detached(priority: .userInitiated) {
            try BrowserDataReader.cookies(browser, folders: folders)
        }.value
        for entry in created {
            guard let list = cookies[entry.plan.sourceFolder], !list.isEmpty else { continue }
            await ImportedCookieStore.add(list, to: session(for: entry.profile.id).dataStore)
        }
        return Set(cookies.values.joined().map { $0.site.lowercased() }).count
    }

    private func markImported(_ browser: ImportSource) {
        var state = importOfferStore.load(with: .shared) ?? ImportOfferState()
        if !state.imported.contains(browser) { state.imported.append(browser) }
        importOfferStore.save(state, with: .shared)
        importOffer.removeAll { $0.source == browser }
    }

    private func openFullDiskAccessSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(url)
    }
}

extension BrowserModel {
    static let importCommands = [
        CommandRunner([.importSources, .importArc, .importArcFolders, .importChrome, .importSafari, .importFromBrowser]) { model, invocation, source in try await model.runImportCommand(invocation, from: source) },
    ]
}
