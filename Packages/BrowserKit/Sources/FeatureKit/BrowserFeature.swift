import WebKit

/// An optional piece of the browser. Features plug into pages through the profile's
/// `WKUserContentController` and never import each other or the UI.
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

    /// Adds the feature's scripts and content rules. Called for every profile when the feature is on,
    /// after the controller was emptied, so it must add everything it needs each time.
    func install(in controller: WKUserContentController) async
}
