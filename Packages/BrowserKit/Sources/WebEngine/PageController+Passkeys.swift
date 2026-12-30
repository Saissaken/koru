import BrowserCore
import Security
import WebKit

/// Hears passkey requests that failed, and tells their page.
@MainActor
final class PasskeyListener: NSObject, WKScriptMessageHandler {
    static let shared = PasskeyListener()

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let webView = message.webView, let page = AgentFrameListener.shared.pages.object(forKey: webView) else { return }
        page.onPasskeyFailure?()
    }
}

/// Passkeys and security keys (WebAuthn). A browser built on WKWebView needs Apple's
/// `com.apple.developer.web-browser.public-key-credential` entitlement for them, and only a paid
/// Developer ID team can ask for it. Without it every request fails, so:
///
/// - The page hears that this browser has no platform authenticator and no passkey autofill, the
///   same answer as a Mac without Touch ID. Sites then offer the password first instead of a
///   passkey prompt that can only fail. `PublicKeyCredential` itself stays, so sites that test for
///   it still see Safari's engine.
/// - A request the page makes anyway that fails is reported, and Koru says why.
///
/// The script runs in the page's own world, where `navigator.credentials` lives. Its message name
/// is random per launch, like the pop-up watch's, so sites can't tell Koru from Safari by it.
/// A build signed with the entitlement turns all of this off by itself (`passkeysWork`).
extension PageController {
    /// Whether this build can use passkeys: its signature carries Apple's browser entitlement
    /// (docs/features/signing.md).
    public static let passkeysWork: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let entitlement = "com.apple.developer.web-browser.public-key-credential" as CFString
        return SecTaskCopyValueForEntitlement(task, entitlement, nil) as? Bool ?? false
    }()

    static let passkeyMessage = PageScriptName.random()

    static let passkeyScript = """
    (() => {
      const handlers = window.webkit && window.webkit.messageHandlers;
      const bridge = handlers && handlers[\(PageScriptName.literal(passkeyMessage))];
      const PKC = window.PublicKeyCredential;
      if (!bridge || typeof PKC !== 'function') return;
      // Swaps a method where it lives, with its own attributes, so the page sees the same shape as Safari's.
      const wrap = (owner, name, apply) => {
        const found = Object.getOwnPropertyDescriptor(owner, name);
        if (!found || typeof found.value !== 'function') return;
        try { Object.defineProperty(owner, name, Object.assign({}, found, { value: new Proxy(found.value, { apply }) })); } catch (e) {}
      };
      const no = () => Promise.resolve(false);
      wrap(PKC, 'isUserVerifyingPlatformAuthenticatorAvailable', no);
      wrap(PKC, 'isConditionalMediationAvailable', no);
      wrap(PKC, 'getClientCapabilities', (target, self, args) => Reflect.apply(target, self, args).then((found) => {
        const result = Object.assign({}, found);
        for (const key of ['conditionalGet', 'conditionalCreate', 'passkeyPlatformAuthenticator',
                           'userVerifyingPlatformAuthenticator', 'hybridTransport']) {
          if (key in result) result[key] = false;
        }
        return result;
      }));
      const container = window.CredentialsContainer && window.CredentialsContainer.prototype;
      if (!container) return;
      for (const name of ['get', 'create']) {
        wrap(container, name, (target, self, args) => {
          const options = args[0];
          const result = Reflect.apply(target, self, args);
          // Passkey autofill waits quietly for a pick; it never needs a notice.
          if (!options || !options.publicKey || options.mediation === 'conditional') return result;
          return result.catch((error) => {
            if (!error || error.name !== 'AbortError') bridge.postMessage(name);
            throw error;
          });
        });
      }
    })();
    """

    /// Adds the script to every page that uses `controller`. Call it again after removing all user scripts.
    public static func installPasskeyFallback(in controller: WKUserContentController) {
        guard !passkeysWork else { return }
        controller.removeScriptMessageHandler(forName: passkeyMessage, contentWorld: .page)
        controller.add(PasskeyListener.shared, contentWorld: .page, name: passkeyMessage)
        controller.addUserScript(WKUserScript(source: passkeyScript, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }

    /// Whether a user script is this one, not a feature's.
    public static func isPasskeyFallbackScript(_ script: WKUserScript) -> Bool { script.source == passkeyScript }
}
