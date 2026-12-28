import AppKit
import BrowserCore
import FeatureKit
import WebKit

/// Light websites drawn dark with Dark Reader's engine (MIT).
/// - Automatic (a setting, on by default): while the Mac is in Dark Mode, a page whose background
///   is light is darkened; pages that are already dark are left alone.
/// - Per site (⇧⌘D, `darkPages.toggleForSite`): always dark, or never, remembered for the future.
/// Runs in its own content world, so pages can't see or tamper with it. `darkpages.js` decides.
/// Dark Reader is only in pages while one can be dark (the Mac in Dark Mode, or a site set to dark),
/// so Light Mode pages don't parse it, and it's read from disk, off the main thread, only the first
/// time a page can be dark. `darkreader.js` is the npm build minified with
/// `npx terser darkreader.js -c -m --comments '/Dark Reader v/'`.
@MainActor
public final class DarkPagesFeature: BrowserFeature {
    public let id = "dark-pages"
    public let displayName = String(localized: "Dark pages")
    public let summary = String(localized: "Shows light websites in dark colors. ⇧⌘D chooses for the site you're on.")
    public let isEnabledByDefault = true
    public let commands = DarkPagesCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(DarkPagesCommands.descriptors.map(\.id))

    static let world = WKContentWorld.world(name: "koru.dark-pages")
    static let messageName = "koruDarkPages"
    /// New light sites reinstall the scripts at most this often, so the next visit is dark from the start.
    static let reinstallDelay: Duration = .seconds(30)

    private weak var host: (any FeatureHost)?
    private var settings = DarkPagesSettings()
    private var detections = DarkPagesDetections()
    private lazy var listener = DetectionListener(feature: self)
    private var pendingReinstall: Task<Void, Never>?
    private var pendingSave: Task<Void, Never>?
    private var appearanceObservation: NSKeyValueObservation?
    /// Whether the last install put Dark Reader in pages.
    private var installedScript = false

    /// Dark Reader and the decider, once `loadSource` has read them.
    private var source: String?
    private var sourceLoad: Task<Void, Never>?

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
        if let data = BackgroundFileWriter.shared.contents(of: settingsURL), let stored = try? JSONDecoder().decode(DarkPagesSettings.self, from: data) {
            settings = stored
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = BackgroundFileWriter.shared.contents(of: detectionsURL), let stored = try? decoder.decode(DarkPagesDetections.self, from: data) {
            detections = stored
        }
        appearanceObservation = NSApplication.shared.observe(\.effectiveAppearance) { _, _ in
            Task { @MainActor [weak self] in self?.appearanceChanged() }
        }
    }

    public func install(in content: FeaturePageContent) {
        installedScript = needsScript
        guard installedScript else { return }
        guard let scriptSource else { return loadSource() }
        content.add(listener, contentWorld: Self.world, name: Self.messageName)
        let script = WKUserScript(
            source: scriptSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true,
            in: Self.world
        )
        content.addUserScript(script)
    }

    public var settingsToggles: [FeatureToggle] {
        [FeatureToggle(.darkPagesAuto, title: String(localized: "Automatically darken light pages"),
                       summary: String(localized: "While your Mac is in Dark Mode. Pages that are already dark stay as they are."),
                       isOn: { [weak self] in self?.settings.autoDarken ?? true })]
    }

    /// Dark Reader and the decider, with today's choices.
    private var scriptSource: String? { source.map { "const KORU_DARK_CONFIG = \(config.json);\n" + $0 } }

    private var config: DarkPagesPageConfig { DarkPagesPageConfig(settings: settings, detections: detections) }
    private var isOn: Bool { host?.isEnabled(featureID: id) ?? false }
    private var needsScript: Bool { settings.needsScript(macIsDark: Self.macIsDark) }

    /// Light Mode to Dark Mode or back: new pages get Dark Reader or not, and open pages that
    /// can be dark now get it without a reload.
    private func appearanceChanged() {
        guard isOn, needsScript != installedScript else { return }
        host?.reinstallFeatures()
        if needsScript, let source = scriptSource {
            host?.runInEveryPage("if (window.__koruDarkPages) return;\n" + source, in: Self.world)
        }
    }

    // MARK: Commands

    /// An agent's status leaves out the sites the user chose: they tell where the user browses (AGT4-3).
    public func run(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        guard invocation.id == .darkPagesStatus, source.isAgent else { return try await run(invocation) }
        var report = await status()
        report.sites = [:]
        return try .json(report)
    }

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .darkPagesStatus:
            let report = await status()
            return try .json(report)
        case .darkPagesAuto:
            settings.autoDarken = invocation.boolean("enabled") ?? !settings.autoDarken
            saveSettings()
            await pushToPages()
            return CommandResult(settings.autoDarken
                ? "Light pages are darkened while your Mac is in Dark Mode."
                : "Pages are only darkened on sites you chose.")
        case .darkPagesToggleForSite:
            let site = try targetSite(from: invocation)
            guard isOn else { throw CommandError.unavailable("Dark pages is off. Turn it on in Settings › Features.") }
            let dark: Bool
            if let enabled = invocation.boolean("enabled") {
                dark = enabled
            } else {
                dark = !(await isDarkNow(site))
            }
            settings.setMode(dark ? .dark : .light, for: site)
            saveSettings()
            await pushToPages()
            return CommandResult(dark ? "\(site) is dark from now on." : "\(site) keeps its own colors from now on.")
        case .darkPagesResetSite:
            let site = try targetSite(from: invocation)
            settings.setMode(nil, for: site)
            saveSettings()
            await pushToPages()
            return CommandResult("\(site) follows the automatic setting again.")
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    private func targetSite(from invocation: CommandInvocation) throws -> String {
        if let typed = invocation.string("site") {
            guard let site = DarkPagesSettings.normalize(typed) else { throw CommandError.invalidValue("site", typed) }
            return site
        }
        guard let url = host?.currentURL, let site = DarkPagesSettings.site(for: url) else {
            throw CommandError.unavailable("No website is open.")
        }
        return site
    }

    /// What the page shows now when it's the one on screen, otherwise what it would show.
    private func isDarkNow(_ site: String) async -> Bool {
        if let state = await pageState(), state.site == site || state.site.hasSuffix("." + site) { return state.isDark }
        return settings.isDark(host: site, macIsDark: Self.macIsDark, pageIsLight: detections.isLight(host: site))
    }

    private struct PageState: Decodable {
        var site: String
        var isDark: Bool
        var pageIsLight: Bool?
    }

    private func pageState() async -> PageState? {
        guard isOn, let text = await host?.runInCurrentPage("return window.__koruDarkPages ? window.__koruDarkPages.state() : null", in: Self.world) else {
            return nil
        }
        return try? JSONDecoder().decode(PageState.self, from: Data(text.utf8))
    }

    private struct Status: Encodable {
        var isEnabled: Bool
        var autoDarken: Bool
        var macIsDark: Bool
        var site: String?
        /// "dark", "light" or nil when the automatic setting decides.
        var siteChoice: DarkPagesSiteMode?
        var isDarkOnPage: Bool?
        var pageIsLight: Bool?
        var sites: [String: DarkPagesSiteMode]
    }

    private func status() async -> Status {
        let site = host?.currentURL.flatMap(DarkPagesSettings.site(for:))
        let page = await pageState()
        return Status(
            isEnabled: isOn,
            autoDarken: settings.autoDarken,
            macIsDark: Self.macIsDark,
            site: site,
            siteChoice: site.flatMap { settings.mode(forHost: $0) },
            isDarkOnPage: isOn ? page?.isDark : false,
            pageIsLight: page?.pageIsLight ?? site.flatMap { detections.isLight(host: $0) },
            sites: settings.sites
        )
    }

    // MARK: Reaching pages

    /// New choices reach open pages now, and pages loaded later through a fresh script.
    /// The page on screen is updated before this returns, so the command's answer matches what you see.
    private func pushToPages() async {
        guard isOn else { return }
        host?.reinstallFeatures()
        let script = "if (!window.__koruDarkPages) return 'missing'; window.__koruDarkPages.update(\(config.json)); return 'ok'"
        // A page loaded before the script was installed (at launch, or with the feature off) gets it now.
        if await host?.runInCurrentPage(script, in: Self.world) == "missing", needsScript, let source = scriptSource {
            _ = await host?.runInCurrentPage(source, in: Self.world)
        }
        host?.runInEveryPage(script, in: Self.world)
    }

    fileprivate func pageReported(site: String, isLight: Bool) {
        let wasFresh = config.light
        detections.record(host: site, isLight: isLight)
        saveDetectionsSoon()
        // Reinstalling sends every feature's scripts and rules to every page again: only when it matters.
        guard config.light != wasFresh, settings.autoDarken, Self.macIsDark, pendingReinstall == nil else { return }
        pendingReinstall = Task { [weak self] in
            try? await Task.sleep(for: Self.reinstallDelay)
            guard let self else { return }
            pendingReinstall = nil
            if isOn { host?.reinstallFeatures() }
        }
    }

    static var macIsDark: Bool {
        NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    // MARK: Storage

    /// Reads Dark Reader and the decider off the main thread, once. When they arrive, pages get them
    /// as after a switch to Dark Mode: new pages from the start, open ones now.
    private func loadSource() {
        guard sourceLoad == nil else { return }
        sourceLoad = Task { [weak self] in
            let source = await Task.detached(priority: .userInitiated) { DarkPagesFeature.readSource() }.value
            guard let self, let source else { return }
            self.source = source
            guard isOn, needsScript else { return }
            host?.reinstallFeatures()
            if let scriptSource { host?.runInEveryPage("if (window.__koruDarkPages) return;\n" + scriptSource, in: Self.world) }
        }
    }

    nonisolated private static func readSource() -> String? {
        guard let engine = resource("darkreader"), let decider = resource("darkpages") else { return nil }
        return engine + "\n;\n" + decider
    }

    nonisolated private static func resource(_ name: String) -> String? {
        Bundle.module.url(forResource: name, withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    private var directory: URL {
        host?.storageDirectory(featureID: id) ?? FileManager.default.temporaryDirectory.appendingPathComponent("koru-dark-pages", isDirectory: true)
    }

    private var settingsURL: URL { directory.appendingPathComponent("Settings.json") }
    private var detectionsURL: URL { directory.appendingPathComponent("Detected.json") }

    private func saveSettings() { save(settings, to: settingsURL) }

    private func saveDetectionsSoon() {
        guard pendingSave == nil else { return }
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self else { return }
            pendingSave = nil
            save(detections, to: detectionsURL)
        }
    }

    /// Written off the main thread and flushed on quit; a failure is logged (`SaveProblems`).
    private func save(_ value: some Encodable, to url: URL) {
        BackgroundFileWriter.shared.write(value, encoder: JSONCoding.pretty(isoDates: true), to: url)
    }
}

/// Hears pages say whether they're light. One per feature, shared by every profile's controller.
@MainActor
private final class DetectionListener: NSObject, WKScriptMessageHandler {
    weak var feature: DarkPagesFeature?

    init(feature: DarkPagesFeature) {
        self.feature = feature
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any],
              let site = body["site"] as? String, let isLight = body["light"] as? Bool else { return }
        // A page may only speak for its own site.
        let origin = message.frameInfo.securityOrigin.host
        guard !origin.isEmpty, DarkPagesSettings.normalize(origin) == DarkPagesSettings.normalize(site) else { return }
        feature?.pageReported(site: site, isLight: isLight)
    }
}
