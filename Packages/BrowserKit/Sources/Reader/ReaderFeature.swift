import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Reader mode: the current page as a clean article, with Mozilla's Readability (Apache-2.0).
/// Runs only when asked, in its own content world, so the page can't see or tamper with it.
/// Toggling off reloads the page.
@MainActor
public final class ReaderFeature: BrowserFeature {
    public let id = "reader"
    public let displayName = String(localized: "Reader mode")
    public let summary = String(localized: "Shows articles without clutter, in a clean, readable layout, with ⇧⌘R.")
    public let isEnabledByDefault = true
    public let commands = ReaderCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(ReaderCommands.descriptors.map(\.id))

    private static let world = WKContentWorld.world(name: "koru.reader")

    private weak var host: (any FeatureHost)?

    private lazy var script: String? = Bundle.module.url(forResource: "Readability", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        .map { ReaderMode.script(engine: $0) }

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
    }

    /// Nothing runs in pages until the command asks.
    public func install(in content: FeaturePageContent) {}

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        guard invocation.id == .readerToggle else { throw CommandError.unknownCommand(invocation.id) }
        guard let host else { throw CommandError.unavailable("Reader mode isn't ready.") }
        guard host.isEnabled(featureID: id) else {
            throw CommandError.unavailable("Reader mode is off. Turn it on in Settings › Features.")
        }
        guard host.currentURL != nil else { throw CommandError.unavailable("No page is open.") }
        guard let script else { throw CommandError.unavailable("Reader mode couldn't load Readability.") }
        let answer = try await host.evaluateInCurrentPage(script, in: Self.world)
        let outcome = ReaderMode.Outcome(answer: answer)
        if outcome == .restore { host.reloadCurrentPage() }
        return CommandResult(ReaderMode.message(for: outcome))
    }
}
