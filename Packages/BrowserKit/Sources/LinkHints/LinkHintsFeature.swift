import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Click links without the mouse, like Vimium. `page.linkHints` (⌘J) puts letters on every link
/// and button in view; typing them clicks it, Esc cancels. With `newTab`, (⇧⌘J) a link opens in
/// a new tab behind this one. Runs in its own content world, so pages can't see or fake the hints.
@MainActor
public final class LinkHintsFeature: BrowserFeature {
    public let id = "link-hints"
    public let displayName = String(localized: "Link hints")
    public let summary = String(localized: "⌘J puts letters on every link and button; type them to click without the mouse.")
    public let isEnabledByDefault = true
    public let commands = LinkHintCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(LinkHintCommands.descriptors.map(\.id))

    static let world = WKContentWorld.world(name: "koru.link-hints")

    private weak var host: (any FeatureHost)?
    /// The tab the hints show in, so switching tabs takes them away.
    private var hintTab: UUID?
    /// Counts runs, so a run that ends because a newer one replaced its hints leaves `hintTab` alone.
    private var runCount = 0

    private lazy var engine: String? = Bundle.module.url(forResource: "link-hints", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
    }

    public func install(in content: FeaturePageContent) {
        guard let engine else { return }
        content.addUserScript(WKUserScript(source: engine, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
    }

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        guard invocation.id == .pageLinkHints else { throw CommandError.unknownCommand(invocation.id) }
        guard isOn else { throw CommandError.unavailable("Link hints are off. Turn them on in Settings › Features.") }
        guard let host, host.currentURL != nil else { throw CommandError.unavailable("Open a page first.") }
        let newTab = invocation.boolean("newTab") ?? false
        let script = "const api = globalThis.__koruLinkHints; if (!api) return null; return await api.show(\(LinkHints.labelSetsJSON), \(newTab));"
        // No timeout: the hints wait for the person, until a hint, Esc, a click, another tab or another page.
        runCount += 1
        let thisRun = runCount
        hintTab = selectedTab
        let raw = await host.runInCurrentPage(script, in: Self.world)
        if runCount == thisRun { hintTab = nil }
        // Nil: the page went away, or it was open before the feature was turned on.
        switch try LinkHints.Answer(raw) {
        case .clicked, .cancelled:
            return CommandResult()
        case .nothing:
            host.showConfirmation(String(localized: "Nothing to Click Here"), symbol: "cursorarrow.slash")
            return CommandResult("There is no link or button in view.")
        case .open(let url):
            _ = host.openTab(url, in: host.activeProfileID, selected: false)
            return CommandResult("Opened \(url.absoluteString) in a new tab.")
        }
    }

    public func pagesDidChange(in profileID: Profile.ID) {
        guard let hintTab, selectedTab != hintTab else { return }
        self.hintTab = nil
        host?.runInEveryPage("globalThis.__koruLinkHints?.cancel(); return true;", in: Self.world)
    }

    private var isOn: Bool { host?.isEnabled(featureID: id) ?? false }

    private var selectedTab: UUID? {
        guard let host else { return nil }
        return host.pages(in: host.activeProfileID).first(where: \.isSelected)?.id
    }
}
