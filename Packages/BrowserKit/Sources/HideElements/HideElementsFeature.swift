import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Hide an element: pick a banner, popup or box on a page and it stays hidden on that site.
/// - `page.hideElement` without a selector shows a picker over the page: the element under the
///   pointer is highlighted, a click hides it, ↑ picks the element around it, Esc cancels.
///   With a selector, it hides what matches.
/// - `site.hiddenElements` lists a site's selectors; `site.unhideAll` shows them again (the lock
///   offers it). Both default to the current site.
/// Runs in its own content world, so pages can't see or change the list. Sites are named like
/// site permissions: the host, with its port when it isn't the default.
@MainActor
public final class HideElementsFeature: BrowserFeature {
    public let id = "hide-elements"
    public let displayName = String(localized: "Hide elements")
    public let summary = String(localized: "Hides a banner, popup or box you pick on a page, on that site from then on.")
    public let isEnabledByDefault = true
    public let commands = HideElementCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(HideElementCommands.descriptors.map(\.id))

    static let world = WKContentWorld.world(name: "koru.hide-elements")

    private weak var host: (any FeatureHost)?
    private var hidden = HiddenElements()
    private var storeURL: URL?
    /// The tab a picker is showing in, so switching tabs closes it instead of leaving it waiting.
    private var pickingTab: UUID?

    private lazy var engine: String? = Bundle.module.url(forResource: "hide-elements", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
        let url = host.storageDirectory(featureID: id).appendingPathComponent("Hidden.json")
        storeURL = url
        if let data = try? Data(contentsOf: url), let stored = try? JSONDecoder().decode(HiddenElements.self, from: data) {
            hidden = stored
        }
    }

    public func install(in content: FeaturePageContent) {
        guard let engine else { return }
        content.addUserScript(WKUserScript(
            source: hidden.scriptVariable + engine,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true,
            in: Self.world
        ))
    }

    // MARK: Commands

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .pageHideElement:
            return try await hideElement(invocation)
        case .siteHiddenElements:
            let site = try site(of: invocation)
            return try .json(Status(isEnabled: isOn, site: site, selectors: hidden.selectors(for: site)))
        case .siteUnhideAll:
            let site = try site(of: invocation)
            let count = hidden.unhideAll(on: site)
            guard count > 0 else { return CommandResult("Nothing is hidden on \(site).") }
            changed(site)
            return CommandResult(count == 1
                ? String(localized: "1 hidden element shows on \(site) again.")
                : String(localized: "\(count) hidden elements show on \(site) again."))
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    private func hideElement(_ invocation: CommandInvocation) async throws -> CommandResult {
        guard isOn else { throw CommandError.unavailable("Hide elements is off. Turn it on in Settings › Features.") }
        guard let host, let site = SitePermissionStore.site(of: host.currentURL) else {
            throw CommandError.unavailable("Hiding works on websites only, and not in private windows.")
        }
        let selector: String
        if let typed = invocation.string("selector") {
            selector = try HiddenElements.validated(typed)
            let answer = try HiddenElementAnswer(try await host.evaluateInCurrentPage(call("check", selector), in: Self.world))
            guard case .matched(let count) = answer, count > 0 else {
                throw CommandError.unavailable("Nothing on this page matches \(selector).")
            }
        } else {
            let hint = String(localized: "Click what to hide. ↑ picks the box around it. Esc cancels.")
            // No timeout: the picker waits for the person, until Esc, a click, another tab or
            // another page. Nil when the page went away meanwhile.
            pickingTab = selectedTab
            let raw = await host.runInCurrentPage(call("pick", hint), in: Self.world)
            pickingTab = nil
            guard let raw else { return CommandResult() }
            switch try HiddenElementAnswer(raw) {
            case .cancelled, .matched:
                return CommandResult()
            case .picked(let picked):
                selector = picked
            }
        }
        // The page may have moved on while the person was picking.
        guard SitePermissionStore.site(of: host.currentURL) == site else { return CommandResult() }
        try hidden.hide(selector, on: site)
        save()
        _ = try? await host.evaluateInCurrentPage(call("hideNow", selector), in: Self.world)
        changed(site)
        host.showConfirmation(String(localized: "Hidden on This Site"), symbol: "eye.slash")
        return CommandResult(String(localized: "Hidden on \(site). Show it again from the lock, or with Show Hidden Elements."))
    }

    public func pagesDidChange(in profileID: Profile.ID) {
        guard let pickingTab, selectedTab != pickingTab else { return }
        self.pickingTab = nil
        host?.runInEveryPage("globalThis.__koruHideElements?.cancel(); return true;", in: Self.world)
    }

    private var selectedTab: UUID? {
        guard let host else { return nil }
        return host.pages(in: host.activeProfileID).first(where: \.isSelected)?.id
    }

    /// `return await __koruHideElements.<name>(<argument>)`, with the argument as a JSON string literal.
    private func call(_ name: String, _ argument: String) -> String {
        let literal = (try? JSONEncoder().encode(argument)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        return "const api = globalThis.__koruHideElements; if (!api) return null; return await api.\(name)(\(literal));"
    }

    /// After the list changed: new pages get it from the script, open pages of `site` at once.
    private func changed(_ site: String) {
        save()
        host?.reinstallFeatures()
        host?.runInEveryPage("globalThis.__koruHideElements?.update(\(hidden.update(for: site))); return true;", in: Self.world)
    }

    private func save() {
        guard let storeURL else { return }
        let encoder = JSONCoding.pretty()
        try? encoder.encode(hidden).write(to: storeURL, options: .atomic)
    }

    private func site(of invocation: CommandInvocation) throws -> String {
        if let typed = invocation.string("site") {
            guard let site = SitePermissionStore.site(of: URL(string: typed.contains("://") ? typed : "https://" + typed)) else {
                throw CommandError.invalidValue("site", typed)
            }
            return site
        }
        guard let site = SitePermissionStore.site(of: host?.currentURL) else { throw CommandError.unavailable("No website is open.") }
        return site
    }

    private var isOn: Bool { host?.isEnabled(featureID: id) ?? false }

    struct Status: Encodable {
        var isEnabled: Bool
        var site: String
        /// CSS selectors hidden there, oldest first.
        var selectors: [String]
    }
}
