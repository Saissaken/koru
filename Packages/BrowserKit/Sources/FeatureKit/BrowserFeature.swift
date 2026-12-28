import AppKit
import BrowserCore
import Foundation
import SwiftUI
import WebKit

/// An optional piece of the browser. Features plug into pages through `FeaturePageContent`
/// and never import each other or the UI.
///
/// To add one: create a target under `Sources/<Name>`, conform to this protocol,
/// and list it in `App/Features.swift`. To remove one, delete both.
@MainActor
public protocol BrowserFeature: AnyObject {
    /// Stable identifier, used to remember whether it's on. For example "dark-pages".
    var id: String { get }
    var displayName: String { get }
    /// One sentence for Settings.
    var summary: String { get }
    var isEnabledByDefault: Bool { get }

    /// Adds the feature's scripts, content rules and script message handlers. Called for every profile when
    /// the feature is on, after the profile's pages were emptied, so it must add everything it needs each time.
    /// Synchronous, so no page is ever made while a profile is half filled.
    func install(in content: FeaturePageContent)

    /// Called once at launch with what the browser lends features. Keep it weakly.
    func attach(to host: any FeatureHost)

    /// Commands this feature declares itself. The browser adds them to its catalog, so ⌘T, the menus,
    /// MCP and `koru` have them only while the feature is in the app. Each also goes in `commandIDs`.
    var commands: [CommandDescriptor] { get }

    /// Commands this feature runs: its own `commands`, or ones still declared in `BuiltInCommands.swift`.
    var commandIDs: Set<CommandID> { get }

    /// Runs one of `commandIDs`. Called even when the feature is off, so status commands can say so.
    func run(_ invocation: CommandInvocation) async throws -> CommandResult

    /// The ⌘T entries of one of `commandIDs` that takes a choice, like one entry per installed extension.
    func commandChoices(for id: CommandID) -> [CommandChoice]

    /// Adjusts each new page's configuration in a profile before its web view is made. Called only while the feature is on.
    func configure(_ configuration: WKWebViewConfiguration, profileID: Profile.ID)

    /// A profile's pages changed: a tab opened, closed, was selected, loaded, woke up or went to sleep.
    /// Coalesced, so it comes at most once per turn of the run loop. See `FeatureHost.pages(in:)`.
    func pagesDidChange(in profileID: Profile.ID)

    /// The Settings pane this feature adds its own section to, if any, and what that section shows
    /// (AR-10). Shown at the end of the pane while the feature is on; the Extensions pane is the
    /// Extensions feature's own and says so when it's off.
    var settingsPane: SettingsPane? { get }
    func settingsView() -> AnyView

    /// Runs one of `commandIDs` for someone: the user, or an agent working in its own tabs.
    /// By default the same as `run(_:)`.
    func run(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult

    /// Whether ⌘T offers one of `commandIDs` right now. For example, not while the Mac can't run it.
    func showsInCommandBar(_ id: CommandID) -> Bool

    /// On/off choices shown under the feature in Settings › Features. Each one runs a command.
    var settingsToggles: [FeatureToggle] { get }

    /// The command a key press runs, for keys the feature takes in the window, like an extension's
    /// shortcut. Asked only when no Koru shortcut has the key, before the page sees it.
    func invocation(forKey event: NSEvent) -> CommandInvocation?
}

/// One choice of a feature in Settings. Changing it runs `command` with `enabled`, so it's a command like any other.
public struct FeatureToggle: Identifiable {
    public let command: CommandID
    public let title: String
    public let summary: String
    public let isOn: @MainActor () -> Bool

    public var id: CommandID { command }

    public init(_ command: CommandID, title: String, summary: String, isOn: @escaping @MainActor () -> Bool) {
        self.command = command
        self.title = title
        self.summary = summary
        self.isOn = isOn
    }
}

extension BrowserFeature {
    public func attach(to host: any FeatureHost) {}
    public var commands: [CommandDescriptor] { [] }
    public var commandIDs: Set<CommandID> { Set(commands.map(\.id)) }
    public var settingsToggles: [FeatureToggle] { [] }
    public func invocation(forKey event: NSEvent) -> CommandInvocation? { nil }
    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        throw CommandError.unknownCommand(invocation.id)
    }
    public func run(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        try await run(invocation)
    }
    public func showsInCommandBar(_ id: CommandID) -> Bool { true }
    public func commandChoices(for id: CommandID) -> [CommandChoice] { [] }
    public func configure(_ configuration: WKWebViewConfiguration, profileID: Profile.ID) {}
    public func pagesDidChange(in profileID: Profile.ID) {}
    public var settingsPane: SettingsPane? { nil }
    public func settingsView() -> AnyView { AnyView(EmptyView()) }
}

/// A tab as features see it. Only a tab that's awake has a web view.
@MainActor
public struct FeaturePage {
    public var id: UUID
    public var url: URL?
    public var title: String
    public var isSelected: Bool
    public var isLoading: Bool
    public var webView: WKWebView?

    public init(id: UUID, url: URL?, title: String, isSelected: Bool, isLoading: Bool, webView: WKWebView?) {
        self.id = id
        self.url = url
        self.title = title
        self.isSelected = isSelected
        self.isLoading = isLoading
        self.webView = webView
    }
}

/// The few things a feature may ask of the browser. Never the UI or its state.
@MainActor
public protocol FeatureHost: AnyObject {
    /// Whether the user has the feature on.
    func isEnabled(featureID: String) -> Bool
    /// The address of the page the user is looking at.
    var currentURL: URL? { get }
    /// Reloads the page the user is looking at (an agent's own tab for an agent's command), so new rules apply to it.
    func reloadCurrentPage()
    /// Installs every feature that's on again, in every profile. For when a feature's rules changed.
    func reinstallFeatures()
    /// A folder of the feature's own, created if needed.
    func storageDirectory(featureID: String) -> URL
    /// A folder of the feature's own inside a profile's folder, created if needed: for what one
    /// profile keeps apart from the others. Deleted with the profile. A private window's is a
    /// temporary folder, removed when the window closes.
    func storageDirectory(featureID: String, profileID: Profile.ID) -> URL

    /// The readable text of a tab: the user's current tab, or for an agent its own tab.
    /// `tabID` picks another tab of the same profile.
    func pageContent(for source: CommandSource, tabID: String?) async throws -> PageContent
    /// Shows a card over the page of `card.tabID` (the current tab when nil). One card at a time:
    /// a new one replaces the one shown.
    func present(_ card: FeatureCard)
    /// Takes the card away, with its animation.
    func dismiss(_ card: FeatureCard)
    /// A short confirmation over the page, like "Copied".
    func showConfirmation(_ text: String, symbol: String)
    /// The profile on screen.
    var activeProfileID: Profile.ID { get }
    /// The tabs of a profile, in sidebar order. Empty for a profile that hasn't been opened since launch.
    func pages(in profileID: Profile.ID) -> [FeaturePage]
    /// Opens an address in a new tab of a profile and returns the tab. Shown only when `selected`.
    @discardableResult
    func openTab(_ url: URL, in profileID: Profile.ID, selected: Bool) -> FeaturePage?
    /// Shows a tab, switching to its profile if needed.
    func selectTab(_ id: UUID)
    func closeTab(_ id: UUID)
    /// Loads an address in a tab, waking it if it sleeps.
    func load(_ url: URL, inTab id: UUID)
    /// The tab's web view, waking the tab if it sleeps.
    func wake(_ id: UUID) -> WKWebView?
    /// Makes the profile's awake pages that `needsRemaking` picks again, so they take what features set
    /// on new pages (a web view takes its configuration only when it's made). Each loads its page again,
    /// as after a reload. Pages holding typed text or playing media, and agents' pages, stay as they are.
    func remakePages(in profileID: Profile.ID, where needsRemaking: (WKWebView) -> Bool) async
    /// Runs a script (a function body) in the main frame of the page the user is looking at (an
    /// agent's own tab for an agent's command), in the given world, and returns its result as text.
    /// nil without a page or when the script fails.
    func runInCurrentPage(_ script: String, in world: WKContentWorld) async -> String?
    /// Runs a script in the main frame of every page that's loaded, in every profile. For choices
    /// that should reach open pages without a reload.
    func runInEveryPage(_ script: String, in world: WKContentWorld)
    /// Runs a function body (as `callAsyncJavaScript` takes it) in the page the user is looking at
    /// (an agent's own tab for an agent's command), in the feature's own content world, and returns its answer when that's a string.
    /// Throws when no page is open.
    func evaluateInCurrentPage(_ functionBody: String, in world: WKContentWorld) async throws -> String?
    /// Shows a small number next to the address of the tab showing `webView`; nil removes it.
    /// The browser clears it when the feature is turned off.
    func setBadge(_ badge: PageBadge?, featureID: String, for webView: WKWebView)
    /// The badge the feature set on the page the user is looking at (an agent's own tab for an agent's command).
    func pageBadge(featureID: String) -> PageBadge?
}

/// A quiet number a feature shows by a page's address, like the requests it blocked there.
public struct PageBadge: Equatable, Sendable {
    /// An SF Symbol name.
    public var symbol: String
    public var count: Int
    /// What the number means, for the tooltip and VoiceOver.
    public var help: String

    public init(symbol: String, count: Int, help: String) {
        self.symbol = symbol
        self.count = count
        self.help = help
    }
}

/// A tab's text, for features that read pages.
public struct PageContent: Sendable, Equatable {
    public var tabID: UUID
    public var title: String
    public var url: URL?
    /// The page's main text: its article or main element when it has one, else the whole body.
    public var text: String
    /// The text the user selected, if any.
    public var selection: String
    /// The page's declared language, like `en` or `pt-BR`, when it has one.
    public var language: String?

    public init(tabID: UUID, title: String, url: URL?, text: String, selection: String = "", language: String? = nil) {
        self.tabID = tabID
        self.title = title
        self.url = url
        self.text = text
        self.selection = selection
        self.language = language
    }
}
