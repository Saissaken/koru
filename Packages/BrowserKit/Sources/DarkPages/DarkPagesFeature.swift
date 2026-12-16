import FeatureKit
import WebKit

/// Light websites drawn dark when the Mac is in Dark Mode, with Dark Reader's engine (MIT).
/// Runs in its own content world, so pages can't see or tamper with it.
@MainActor
public final class DarkPagesFeature: BrowserFeature {
    public let id = "dark-pages"
    public let displayName = String(localized: "Dark pages")
    public let summary = String(localized: "Shows light websites in dark colors while your Mac is in Dark Mode.")
    public let isEnabledByDefault = true

    private lazy var engine: String? = Bundle.module.url(forResource: "darkreader", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    public init() {}

    public func install(in controller: WKUserContentController) async {
        guard let engine else { return }
        let start = """
        ;DarkReader.setFetchMethod(window.fetch);
        DarkReader.auto({ brightness: 100, contrast: 95, sepia: 0 });
        """
        let script = WKUserScript(
            source: engine + start,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true,
            in: WKContentWorld.world(name: "koru.dark-pages")
        )
        controller.addUserScript(script)
    }
}
