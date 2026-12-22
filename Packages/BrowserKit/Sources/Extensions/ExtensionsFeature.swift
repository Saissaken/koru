import AppKit
import BrowserCore
import FeatureKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// Chrome extensions, run by WebKit's extension engine (`WKWebExtensionController`).
/// Installed from the Chrome Web Store, a folder, a .zip or a .crx, once for every profile;
/// each profile gets its own controller, so extensions keep a profile's data apart.
@MainActor
public final class ExtensionsFeature: BrowserFeature {
    public let id = "extensions"
    public let displayName = String(localized: "Chrome extensions")
    public let summary = String(localized: "Runs extensions from the Chrome Web Store, a folder, a .zip or a .crx.")
    public let isEnabledByDefault = true
    public let commands = ExtensionCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(ExtensionCommands.descriptors.map(\.id))

    /// What Settings shows. Kept in step with what's installed and running.
    let state = ExtensionsState()
    weak var host: (any FeatureHost)?
    private var profiles: [Profile.ID: ExtensionProfile] = [:]
    private var updateChecks: Task<Void, Never>?
    private lazy var webStoreButton = WebStoreButton(feature: self)

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
        if let data = try? Data(contentsOf: listURL), let list = try? JSONDecoder.extensions.decode(InstalledExtensions.self, from: data) {
            state.installed = list
        }
        if let data = try? Data(contentsOf: preferencesURL), let preferences = try? JSONDecoder().decode(ExtensionPreferences.self, from: data) {
            state.preferences = preferences
        }
        updateChecks = scheduleUpdateChecks()
    }

    public func install(in content: FeaturePageContent) {
        webStoreButton.install(in: content)
    }

    // MARK: Pages

    /// Pages get the profile's controller only while an extension is on: a controller costs every page load
    /// time and memory even with nothing loaded. Pages open at the first install are made again (`startInOpenPages`).
    public func configure(_ configuration: WKWebViewConfiguration, profileID: Profile.ID) {
        guard !state.installed.enabled.isEmpty else { return }
        configuration.webExtensionController = profile(profileID, store: configuration.websiteDataStore).controller
    }

    public func pagesDidChange(in profileID: Profile.ID) {
        profiles[profileID]?.sync()
    }

    /// The profile's extensions, started the first time one of its pages is made with one on.
    private func profile(_ profileID: Profile.ID, store: WKWebsiteDataStore) -> ExtensionProfile {
        if let existing = profiles[profileID] { return existing }
        let profile = ExtensionProfile(
            profileID: profileID, store: store, host: host!,
            remembered: { [weak self] id in self?.state.preferences.grants(of: id, in: profileID) ?? ExtensionGrants() },
            remember: { [weak self] id, grants in
                guard let self, state.preferences.remember(grants, of: id, in: profileID) else { return }
                savePreferences()
            },
            siteAccess: { [weak self] id in self?.state.preferences.siteAccess(of: id) ?? .allSites }
        )
        profiles[profileID] = profile
        Task {
            for installed in state.installed.enabled { await profile.load(installed, from: folder(of: installed.id)) }
            profile.sync()
            refreshState()
        }
        return profile
    }

    // MARK: Storage

    private var directory: URL { host?.storageDirectory(featureID: id) ?? FileManager.default.temporaryDirectory }
    private var listURL: URL { directory.appendingPathComponent("Extensions.json") }
    private var preferencesURL: URL { directory.appendingPathComponent("Preferences.json") }
    private var packages: URL { directory.appendingPathComponent("Packages", isDirectory: true) }
    private func folder(of id: String) -> URL { packages.appendingPathComponent(id, isDirectory: true) }

    private func save() {
        let encoder = JSONCoding.pretty(isoDates: true)
        guard let data = try? encoder.encode(state.installed) else { return }
        try? data.write(to: listURL, options: .atomic)
    }

    func savePreferences() {
        let encoder = JSONCoding.pretty()
        guard let data = try? encoder.encode(state.preferences) else { return }
        try? data.write(to: preferencesURL, options: .atomic)
    }

    private func refreshState() {
        var errors: [String: String] = [:]
        var warnings: [String: [String]] = [:]
        var running: Set<String> = []
        var icons: [String: NSImage] = [:]
        var options: Set<String> = []
        var commands: [String: [ExtensionCommandInfo]] = [:]
        for profile in profiles.values {
            errors.merge(profile.loadErrors) { first, _ in first }
            warnings.merge(profile.loadWarnings) { first, _ in first }
            for (id, context) in profile.contexts {
                running.insert(id)
                if icons[id] == nil, let icon = context.webExtension.icon(for: NSSize(width: 32, height: 32)) { icons[id] = icon }
                if context.optionsPageURL != nil { options.insert(id) }
                if commands[id] == nil { commands[id] = context.commands.map(ExtensionCommandInfo.init) }
            }
        }
        state.loadErrors = errors
        state.loadWarnings = warnings
        state.running = running
        state.icons = icons
        state.withOptions = options
        state.commands = commands
    }

    // MARK: Commands

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .extensionsList:
            return try .json(state.installed.extensions.map { ExtensionInfo($0, running: state.running.contains($0.id), error: state.loadErrors[$0.id],
                                                                         warnings: state.loadWarnings[$0.id] ?? [], commands: state.commands[$0.id] ?? [],
                                                                         siteAccess: state.preferences.siteAccess(of: $0.id).summary) })
        case .extensionsInstall:
            guard let source = try await chooseSource(invocation.string("source")) else { return CommandResult("Nothing was installed.") }
            let installed = try await install(from: source)
            return CommandResult("Installed \(installed.name) \(installed.version).")
        case .extensionsRemove:
            let installed = try find(invocation)
            remove(installed)
            return CommandResult("Removed \(installed.name).")
        case .extensionsToggle:
            let installed = try find(invocation)
            let on = invocation.boolean("enabled") ?? !installed.isEnabled
            await setEnabled(installed, on)
            return CommandResult(on ? "\(installed.name) is on." : "\(installed.name) is off.")
        case .extensionsUse:
            let installed = try find(invocation)
            guard installed.isEnabled else { throw CommandError.unavailable("\(installed.name) is off. Turn it on first.") }
            guard let host, let profile = profiles[host.activeProfileID] else { throw CommandError.unavailable("Open a page first.") }
            profile.sync()
            try profile.performAction(installed.id)
            return CommandResult()
        case .extensionsOptions:
            let installed = try find(invocation)
            guard let host, let url = profiles[host.activeProfileID]?.optionsPage(of: installed.id) else {
                throw CommandError.unavailable("\(installed.name) has no settings page, or isn't running.")
            }
            host.openTab(url, in: host.activeProfileID, selected: true)
            return CommandResult()
        case .extensionsDeveloperMode:
            state.preferences.developerMode = invocation.boolean("on") ?? !state.preferences.developerMode
            savePreferences()
            return CommandResult(state.preferences.developerMode
                ? "Extension developer mode is on: folders and .zip files can be installed."
                : "Extension developer mode is off: only Web Store extensions and .crx files can be installed.")
        case .extensionsSiteAccess:
            return try await setSiteAccess(invocation)
        case .extensionsCheckUpdates:
            return try await checkForUpdates(prompt: .whenAccessGrows)
        case .extensionsCommand:
            let text = invocation.string("command") ?? ""
            guard let name = ExtensionCommandName(parsing: text), let installed = state.installed.find(name.extensionKey) else {
                throw CommandError.invalidValue("command", text)
            }
            guard installed.isEnabled else { throw CommandError.unavailable("\(installed.name) is off. Turn it on first.") }
            guard let host, let profile = profiles[host.activeProfileID] else { throw CommandError.unavailable("Open a page first.") }
            profile.sync()
            try profile.performCommand(name.command, of: installed.id)
            return CommandResult()
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    public func commandChoices(for id: CommandID) -> [CommandChoice] {
        let all = state.installed.extensions
        switch id {
        case .extensionsSiteAccess:
            return all.map { installed in
                let title = state.preferences.siteAccess(of: installed.id) == .allSites
                    ? String(localized: "Run \(installed.name) Only on Click")
                    : String(localized: "Run \(installed.name) on All Sites")
                return CommandChoice(.string(installed.id), title: title, keywords: ["site access", "permissions"])
            }
        case .extensionsRemove:
            return all.map { CommandChoice(.string($0.id), title: String(localized: "Remove \($0.name)")) }
        case .extensionsToggle:
            return all.map { installed in
                let title = installed.isEnabled ? String(localized: "Turn Off \(installed.name)") : String(localized: "Turn On \(installed.name)")
                return CommandChoice(.string(installed.id), title: title)
            }
        case .extensionsUse:
            return all.filter { $0.isEnabled && state.running.contains($0.id) }.map { CommandChoice(.string($0.id), title: $0.name, keywords: ["extension"]) }
        case .extensionsCommand:
            return all.filter { $0.isEnabled && state.running.contains($0.id) }.flatMap { installed in
                (state.commands[installed.id] ?? []).map { command in
                    let name = ExtensionCommandName(extension: installed.id, command: command.id)
                    let title = command.shortcut.map { "\(installed.name): \(command.title) (\($0))" } ?? "\(installed.name): \(command.title)"
                    return CommandChoice(.string(name.text), title: title, keywords: ["extension", "shortcut", installed.name])
                }
            }
        case .extensionsOptions:
            return all.filter { state.withOptions.contains($0.id) }.map { CommandChoice(.string($0.id), title: String(localized: "\($0.name) Settings")) }
        default:
            return []
        }
    }

    private func find(_ invocation: CommandInvocation) throws -> InstalledExtension {
        let key = invocation.string("extension") ?? ""
        guard let installed = state.installed.find(key) else { throw CommandError.invalidValue("extension", key) }
        return installed
    }

    /// Which sites an extension may reach; without `access`, switches between all sites and on click.
    private func setSiteAccess(_ invocation: CommandInvocation) async throws -> CommandResult {
        let installed = try find(invocation)
        let current = state.preferences.siteAccess(of: installed.id)
        let access: ExtensionSiteAccess
        if let choice = invocation.string("access") {
            guard let chosen = ExtensionSiteAccess(choice, sites: invocation.string("sites")) else {
                throw CommandError.invalidValue("access (all, click, or sites with the sites)", choice)
            }
            access = chosen
        } else {
            access = current == .allSites ? .onClick : .allSites
        }
        state.preferences.setSiteAccess(access, of: installed.id)
        savePreferences()
        // Loaded again, so it holds only what the new choice gives it.
        if installed.isEnabled {
            for profile in profiles.values {
                profile.unload(installed.id)
                await profile.load(installed, from: folder(of: installed.id))
                profile.sync()
            }
        }
        refreshState()
        return CommandResult("\(installed.name): \(access.summary)")
    }

    /// An extension's keyboard shortcut, from `commands` in its manifest. Koru's own shortcuts come first.
    public func invocation(forKey event: NSEvent) -> CommandInvocation? {
        guard let host, let name = profiles[host.activeProfileID]?.command(for: event) else { return nil }
        return CommandInvocation(.extensionsCommand, ["command": .string(name.text)])
    }

    // MARK: Installing

    /// The source given, else the Web Store page on screen, else a file picker. nil when the picker was cancelled.
    private func chooseSource(_ text: String?) async throws -> ExtensionSource? {
        let home = Self.home
        if let text, !text.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let source = ExtensionSource.parse(text, home: home) else { throw CommandError.invalidValue("Chrome Web Store link, id or path", text) }
            return source
        }
        if let url = host?.currentURL, let id = ChromeWebStore.id(in: url.absoluteString) { return .webStore(id) }
        return pickFile().map { .file($0.path) }
    }

    /// The user's home folder. Inside the sandbox `NSHomeDirectory()` is the app's container instead.
    private static var home: URL {
        if let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: directory), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    private func pickFile() -> URL? {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Install Extension")
        panel.message = String(localized: "Choose an extension's folder, or a .zip or .crx file.")
        panel.prompt = String(localized: "Install")
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        var types: [UTType] = [.zip, .folder]
        if let crx = UTType(filenameExtension: "crx") { types.append(crx) }
        panel.allowedContentTypes = types
        return panel.runModal() == .OK ? panel.url : nil
    }

    func install(from source: ExtensionSource, prompt: InstallPrompt = .always) async throws -> InstalledExtension {
        state.busy = true
        defer { state.busy = false }
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("koru-extension-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: staging) }

        var packageID: String?
        switch source {
        case .webStore(let storeID):
            let data = try await download(storeID)
            packageID = try ExtensionInstaller.unpack(data, to: staging) { package in
                guard package.id == storeID else { throw ExtensionInstaller.Failure.wrongExtension(expected: storeID, got: package.id) }
                try PackageSignature.verify(package, requireWebStore: true)
            }
        case .file(let path):
            let url = URL(fileURLWithPath: path)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else {
                throw CommandError.unavailable("Koru can't find or open \(path). Run Install Extension without a path to pick it, or put it in Downloads.")
            }
            if isFolder.boolValue {
                try state.preferences.checkSigned(nil)
                try FileManager.default.copyItem(at: url, to: staging)
            } else {
                let data: Data
                do { data = try Data(contentsOf: url) } catch {
                    throw CommandError.unavailable("Koru may only open files you pick or that are in Downloads. Run Install Extension without a path to pick it.")
                }
                try state.preferences.checkSigned(data)
                packageID = try ExtensionInstaller.unpack(data, to: staging) { package in
                    try PackageSignature.verify(package, requireWebStore: false)
                }
            }
        }

        let manifest = try ExtensionInstaller.manifest(in: staging)
        // The same folder or file installed again updates it rather than adding a copy.
        let previous = state.installed.extensions.first { $0.source == source && packageID == nil && manifest.key == nil }
        let extensionID = previous?.id ?? InstalledExtension.id(for: manifest, source: source, packageID: packageID)
        if let existing = state.installed.conflict(id: extensionID, source: source) {
            throw CommandError.unavailable(
                "“\(existing.name)” is already installed from somewhere else with the same id. Remove it first to install this one."
            )
        }
        let installed = InstalledExtension(id: extensionID, manifest: manifest, source: source)
        let current = state.installed.find(extensionID)
        // An update asking for nothing new goes in without a question, as in Chrome.
        let asksNothingNew = current.map { !installed.asksForMore(than: $0) } ?? false
        if prompt == .always || !asksNothingNew {
            guard prompt != .never else { throw UpdateNeedsApproval(name: installed.name) }
            guard confirm(installed, manifest: manifest, isUpdate: current != nil) else {
                throw CommandError.unavailable("Nothing was installed.")
            }
        }

        for profile in profiles.values { profile.unload(extensionID) }
        try ExtensionInstaller.place(staging, id: extensionID, in: packages)
        state.installed.add(installed)
        save()
        if let current = state.installed.find(extensionID), current.isEnabled {
            for profile in profiles.values {
                await profile.load(current, from: folder(of: extensionID))
                profile.sync()
            }
        }
        refreshState()
        await startInOpenPages()
        return state.installed.find(extensionID) ?? installed
    }

    /// A web view takes the controller only when it's made, so pages made while no extension was on
    /// are made again, in the profile on screen and every started one. That starts the profile's
    /// extensions now, and they run in the open tabs without waiting for a new page.
    private func startInOpenPages() async {
        guard let host, !state.installed.enabled.isEmpty else { return }
        for profileID in Set(profiles.keys).union([host.activeProfileID]) {
            await host.remakePages(in: profileID) { $0.configuration.webExtensionController == nil }
        }
    }

    private func download(_ storeID: String) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: ChromeWebStore.downloadURL(id: storeID, chromeVersion: ChromeWebStore.chromeVersion()))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, !data.isEmpty else {
            throw CommandError.unavailable(
                "The Chrome Web Store has no extension \(storeID), or didn't answer (HTTP \(status), \(data.count) bytes)."
            )
        }
        return data
    }

    /// Asks before an extension runs, with what it can reach, as Chrome does.
    private func confirm(_ installed: InstalledExtension, manifest: ExtensionManifest, isUpdate: Bool) -> Bool {
        #if DEBUG
        // The extension check in CI installs without anyone to click.
        if UserDefaults.standard.bool(forKey: "ExtensionCheck") { return true }
        #endif
        let alert = NSAlert()
        alert.messageText = isUpdate ? String(localized: "Update “\(installed.name)”?") : String(localized: "Add “\(installed.name)”?")
        var details = [installed.accessSummary]
        if !installed.permissions.isEmpty { details.append(String(localized: "It also uses: \(installed.permissions.joined(separator: ", ")).")) }
        let later = manifest.optionalPermissions + manifest.optionalHosts
        if !later.isEmpty {
            details.append(String(localized: "It may ask you later for: \(later.joined(separator: ", ")). Koru asks you first."))
        }
        details.append(String(localized: "It runs in every profile, with each profile's own data."))
        alert.informativeText = details.joined(separator: "\n\n")
        alert.addButton(withTitle: isUpdate ? String(localized: "Update") : String(localized: "Add Extension"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: Removing and turning off

    private func remove(_ installed: InstalledExtension) {
        for profile in profiles.values {
            profile.unload(installed.id)
            profile.removeData(of: installed.id)
        }
        try? FileManager.default.removeItem(at: folder(of: installed.id))
        state.installed.remove(installed.id)
        save()
        state.preferences.forget(installed.id)
        savePreferences()
        refreshState()
    }

    private func setEnabled(_ installed: InstalledExtension, _ on: Bool) async {
        state.installed.setEnabled(installed.id, on)
        save()
        for profile in profiles.values {
            if on {
                await profile.load(installed, from: folder(of: installed.id))
                profile.sync()
            } else {
                profile.unload(installed.id)
            }
        }
        refreshState()
        if on { await startInOpenPages() }
    }

    // MARK: Settings

    public var settingsPane: SettingsPane? { .extensions }

    public func settingsView() -> AnyView { AnyView(ExtensionsSettings(feature: self, state: state)) }

    /// Runs a command from Settings, showing what went wrong there.
    func perform(_ invocation: CommandInvocation) {
        Task {
            do {
                state.message = nil
                _ = try await run(invocation)
            } catch {
                state.message = (error as? CustomStringConvertible)?.description ?? error.localizedDescription
            }
        }
    }

    func openWebStore() {
        guard let host else { return }
        host.openTab(URL(string: "https://chromewebstore.google.com/")!, in: host.activeProfileID, selected: true)
    }
}

/// What Settings › Extensions shows.
@MainActor @Observable
final class ExtensionsState {
    var installed = InstalledExtensions()
    var preferences = ExtensionPreferences()
    var running: Set<String> = []
    var loadErrors: [String: String] = [:]
    var loadWarnings: [String: [String]] = [:]
    var icons: [String: NSImage] = [:]
    var withOptions: Set<String> = []
    /// Each running extension's own commands, by id.
    var commands: [String: [ExtensionCommandInfo]] = [:]
    var busy = false
    var message: String?
}

/// One of an extension's own commands, with its shortcut as menus draw it (⌥⇧K).
struct ExtensionCommandInfo: Encodable, Hashable {
    var id: String
    var title: String
    var shortcut: String?

    @MainActor
    init(_ command: WKWebExtension.Command) {
        id = command.id
        title = command.title
        guard let key = command.activationKey, !key.isEmpty else { return }
        var modifiers: KeyChord.Modifiers = []
        let flags = command.modifierFlags
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        shortcut = KeyChord(key, modifiers).description
    }
}

/// One extension in `extensions.list`.
struct ExtensionInfo: Encodable {
    var id: String
    var name: String
    var version: String
    var summary: String
    var isEnabled: Bool
    var isRunning: Bool
    var source: String
    var access: String
    var permissions: [String]
    var hosts: [String]
    var error: String?
    /// What WebKit noted while loading it, like an API it doesn't offer.
    var warnings: [String]
    /// Its own commands and their shortcuts, for `extensions.command`.
    var commands: [ExtensionCommandInfo]
    /// Which sites it may reach, as you chose (`extensions.siteAccess`).
    var siteAccess: String

    init(_ installed: InstalledExtension, running: Bool, error: String?, warnings: [String], commands: [ExtensionCommandInfo], siteAccess: String) {
        id = installed.id
        name = installed.name
        version = installed.version
        summary = installed.summary
        isEnabled = installed.isEnabled
        isRunning = running
        switch installed.source {
        case .webStore(let id): source = ChromeWebStore.pageURL(id: id).absoluteString
        case .file(let path): source = path
        }
        access = installed.accessSummary
        permissions = installed.permissions
        hosts = installed.hosts
        self.error = error
        self.warnings = warnings
        self.commands = commands
        self.siteAccess = siteAccess
    }
}

extension JSONDecoder {
    static var extensions: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
