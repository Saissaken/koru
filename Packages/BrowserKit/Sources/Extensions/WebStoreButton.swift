import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// "Add to Koru" on the Chrome Web Store's extension pages, next to its "Add to Chrome" button.
/// The button lives in the feature's own script world, so the page can't see its script or post
/// its messages; it asks only to install the extension of the page on screen, through
/// `extensions.install`, which asks you first as always.
@MainActor
final class WebStoreButton: NSObject, WKScriptMessageHandlerWithReply {
    static let world = WKContentWorld.world(name: "koru.extensions")
    static let handlerName = "koruExtensions"
    static let storeHost = "chromewebstore.google.com"

    private weak var feature: ExtensionsFeature?

    init(feature: ExtensionsFeature) {
        self.feature = feature
    }

    func install(in content: FeaturePageContent) {
        content.addScriptMessageHandler(self, contentWorld: Self.world, name: Self.handlerName)
        content.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
    }

    /// The extension is the one in the address of the page that asked, never one the message names.
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard message.frameInfo.isMainFrame, let feature,
              let url = message.webView?.url, url.host?.lowercased() == Self.storeHost,
              let id = ChromeWebStore.id(in: url.absoluteString) else { return (nil, "Not an extension page.") }
        await feature.installFromWebStoreButton(id)
        return (nil, nil)
    }

    /// Does nothing outside the store. The store is a single-page app: the button follows its
    /// address and is put back when the page redraws the header.
    private var script: String {
        let label = (try? JSONEncoder().encode(String(localized: "Add to Koru"))).map { String(decoding: $0, as: UTF8.self) } ?? #""Add to Koru""#
        return """
        (() => {
          if (location.hostname !== "\(Self.storeHost)") return;
          const label = \(label);
          const extensionID = () => location.pathname.split("/").reverse().find((part) => /^[a-p]{32}$/.test(part)) ?? null;
          let holder = null;
          const make = () => {
            const element = document.createElement("koru-add-extension");
            const root = element.attachShadow({ mode: "closed" });
            const style = document.createElement("style");
            style.textContent = "button{font:500 14px -apple-system,system-ui,sans-serif;padding:9px 18px;margin-inline-start:8px;border:0;border-radius:20px;background:#0b57d0;color:#fff;cursor:pointer}button:hover{background:#0842a0}";
            const button = document.createElement("button");
            button.type = "button";
            button.textContent = label;
            button.addEventListener("click", (event) => {
              event.preventDefault();
              event.stopPropagation();
              if (!event.isTrusted) return;
              webkit.messageHandlers.\(Self.handlerName).postMessage({ type: "install" }).catch(() => {});
            });
            root.append(style, button);
            return element;
          };
          const storeButton = () => [...document.querySelectorAll("button")]
            .find((button) => /chrome/i.test(button.textContent ?? "") && button.offsetParent !== null);
          const place = () => {
            if (!extensionID()) { holder?.remove(); return; }
            holder ??= make();
            const anchor = storeButton();
            if (anchor) {
              if (anchor.nextElementSibling !== holder) { holder.style.cssText = ""; anchor.after(holder); }
            } else if (!holder.isConnected) {
              holder.style.cssText = "position:fixed;top:76px;right:24px;z-index:2147483647";
              document.documentElement.append(holder);
            }
          };
          let pending = false;
          new MutationObserver(() => {
            if (pending) return;
            pending = true;
            setTimeout(() => { pending = false; place(); }, 250);
          }).observe(document.documentElement, { childList: true, subtree: true });
          place();
        })();
        """
    }
}

extension ExtensionsFeature {
    /// Runs `extensions.install` for the store page's extension and says how it went.
    func installFromWebStoreButton(_ id: String) async {
        do {
            let result = try await run(CommandInvocation(.extensionsInstall, ["source": .string(id)]))
            host?.showConfirmation(result.text, symbol: "puzzlepiece.extension")
        } catch {
            let text = (error as? CustomStringConvertible)?.description ?? error.localizedDescription
            host?.showConfirmation(text, symbol: "exclamationmark.triangle")
        }
    }
}
