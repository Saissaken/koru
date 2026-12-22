import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Raw files shown formatted: a tab that loads a bare Markdown, JSON, CSV/TSV or source file
/// (from the web or from disk) shows it rendered, as a collapsible tree, as a table or with
/// colored code; `viewer.toggleRaw` or the Raw button shows the file's own text again.
/// The script runs at document end in its own content world and returns at once on any page that
/// isn't the browser's plain text view of a file, so web pages pay nothing for it. The rules for
/// which files it formats live in `TextViewer`.
@MainActor
public final class ViewerFeature: BrowserFeature {
    public let id = "viewer"
    public let displayName = String(localized: "File viewer")
    public let summary = String(localized: "Markdown, JSON, CSV and code files open formatted, with a button for the raw text.")
    public let isEnabledByDefault = true
    public let commands = ViewerCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(ViewerCommands.descriptors.map(\.id))

    static let world = WKContentWorld.world(name: "koru.viewer")

    private weak var host: (any FeatureHost)?

    private lazy var script: String? = Bundle.module.url(forResource: "viewer", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        .map { (engine: String) -> String in
            let labels = [
                "raw": String(localized: "Raw"),
                "formatted": String(localized: "Formatted"),
                "more": String(localized: "Show More"),
            ]
            let labelsJSON = (try? JSONEncoder().encode(labels)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
            return "(() => {\n'use strict';\nconst RULES = \(TextViewer.rulesJSON);\nconst LABELS = \(labelsJSON);\n" + engine + "\n})();\n"
        }

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
    }

    public func install(in content: FeaturePageContent) {
        guard let script else { return }
        content.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
    }

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        guard invocation.id == .viewerToggleRaw else { throw CommandError.unknownCommand(invocation.id) }
        guard let host, host.isEnabled(featureID: id) else {
            throw CommandError.unavailable("The file viewer is off. Turn it on in Settings › Features.")
        }
        guard host.currentURL != nil else { throw CommandError.unavailable("Open a page first.") }
        let raw = await host.runInCurrentPage("const api = globalThis.__koruViewer; return api ? api.toggleRaw() : null;", in: Self.world)
        switch try TextViewer.Answer(raw) {
        case .raw: return CommandResult("Showing the file's raw text.")
        case .formatted: return CommandResult("Showing the file formatted.")
        }
    }
}
