import WebKit

/// What a feature may put into a profile's pages: scripts, script message handlers and content rule
/// lists. It holds the profile's `WKUserContentController` without handing it out, so a feature can't
/// read or take away what Koru or another feature added.
@MainActor
public struct FeaturePageContent {
    private weak var controller: WKUserContentController?
    /// Tells profiles apart, for a feature that keeps what it installed per profile.
    public let key: ObjectIdentifier

    public init(_ controller: WKUserContentController) {
        self.controller = controller
        key = ObjectIdentifier(controller)
    }

    /// False once the profile closed. A feature that changes its rules later skips closed profiles.
    public var isOpen: Bool { controller != nil }

    public func addUserScript(_ script: WKUserScript) {
        controller?.addUserScript(script)
    }

    /// Adds a handler that pages post messages to. One already there with the same name and world
    /// goes first: adding a name twice raises an exception.
    public func add(_ handler: any WKScriptMessageHandler, contentWorld world: WKContentWorld, name: String) {
        controller?.removeScriptMessageHandler(forName: name, contentWorld: world)
        controller?.add(handler, contentWorld: world, name: name)
    }

    /// Adds a handler that answers pages' messages, like `add(_:contentWorld:name:)`.
    public func addScriptMessageHandler(_ handler: any WKScriptMessageHandlerWithReply, contentWorld world: WKContentWorld, name: String) {
        controller?.removeScriptMessageHandler(forName: name, contentWorld: world)
        controller?.addScriptMessageHandler(handler, contentWorld: world, name: name)
    }

    /// Adds compiled content rules. A list with the identifier of one already there replaces it.
    public func add(_ list: WKContentRuleList) {
        controller?.add(list)
    }

    /// Takes away rules the feature added.
    public func remove(_ list: WKContentRuleList) {
        controller?.remove(list)
    }
}
