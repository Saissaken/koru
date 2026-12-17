import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Full screen in the window: a video or game that goes full screen fills the page's part of the
/// window, and the window, the sidebar and other apps stay where they are. Off by default; turn it
/// on with `features.toggle` (`full-screen-in-page`) or in Settings. Esc leaves, like real full screen.
///
/// The script replaces the page's Fullscreen API (`requestFullscreen`, `fullscreenElement`, the
/// `fullscreenchange` event and their `webkit` names) in every frame. A frame that goes full screen
/// asks its page to stretch the frame too, so embedded players fill the page. It has to run in the
/// page's own world for the page to call it; it reports nothing to Koru.
@MainActor
public final class FullScreenInPageFeature: BrowserFeature {
    public let id = "full-screen-in-page"
    public let displayName = String(localized: "Full screen in the window")
    public let summary = String(localized: "Videos and games that go full screen fill the page instead of the whole screen. The window and sidebar stay.")
    public let isEnabledByDefault = false

    private lazy var engine: String? = Bundle.module.url(forResource: "full-screen-in-page", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    public init() {}

    public func install(in controller: WKUserContentController) {
        guard let engine else { return }
        controller.addUserScript(WKUserScript(source: engine, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }
}
