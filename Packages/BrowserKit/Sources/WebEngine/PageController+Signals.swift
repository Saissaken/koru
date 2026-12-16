import BrowserCore
import WebKit

/// Receives what pages tell the window: the link under the pointer, and sound starting or stopping.
final class PageSignalListener: NSObject, WKScriptMessageHandler {
    static let shared = PageSignalListener()

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let webView = message.webView, let page = AgentFrameListener.shared.pages.object(forKey: webView),
              let body = message.body as? [String: Any] else { return }
        if let link = body["link"] as? String {
            page.onLinkHover?(link.isEmpty ? nil : URL(string: link))
        } else if let sound = body["sound"] as? Bool {
            page.soundChanged(sound, in: message.frameInfo)
        }
    }
}

/// The link under the pointer, for the address at the bottom of the page, and whether the page
/// makes sound, so the media keys and ⌘T control the tab that played last.
/// One small script in every frame, in Koru's own world, so pages can't see or change it.
extension PageController {
    static let signalsWorld = WKContentWorld.world(name: "koru-signals")
    static let signalsMessage = "koruSignals"

    static let signalsScript = """
    (() => {
      if (window.__koruSignals) return;
      window.__koruSignals = true;
      const post = (body) => { try { webkit.messageHandlers.koruSignals.postMessage(body); } catch (e) {} };

      let link = null;
      const linkUnder = (node) => {
        const element = node instanceof Element ? node : (node && node.parentElement);
        const anchor = element && element.closest('a[href], area[href]');
        if (!anchor) return '';
        const raw = anchor.href && anchor.href.baseVal !== undefined ? anchor.href.baseVal : anchor.href;
        try { return new URL(String(raw), document.baseURI).href; } catch (e) { return ''; }
      };
      const hover = (href) => { if (href !== link) { link = href; post({ link: href }); } };
      document.addEventListener('mouseover', (event) => hover(linkUnder(event.target)), true);
      document.addEventListener('mouseout', (event) => { if (!event.relatedTarget) hover(''); }, true);
      document.addEventListener('mousedown', () => hover(''), true);
      window.addEventListener('pagehide', () => hover(''), true);

      let lastPlayed = null;
      const audible = (media) => !media.paused && !media.ended && !media.muted && media.volume > 0;
      const sound = (event) => {
        const media = event.target;
        if (!(media instanceof HTMLMediaElement)) return;
        if (audible(media)) { lastPlayed = media; post({ sound: true }); } else { post({ sound: false }); }
      };
      for (const type of ['playing', 'pause', 'ended', 'volumechange', 'emptied']) document.addEventListener(type, sound, true);
      window.__koruResumeMedia = () => {
        if (!lastPlayed || !lastPlayed.isConnected) return false;
        lastPlayed.play().catch(() => {});
        return true;
      };
    })();
    """

    /// Adds the script to every page that uses `controller`. Call it again after removing all user scripts.
    public static func installPageSignals(in controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: signalsMessage, contentWorld: signalsWorld)
        controller.add(PageSignalListener.shared, contentWorld: signalsWorld, name: signalsMessage)
        controller.addUserScript(WKUserScript(source: signalsScript, injectionTime: .atDocumentEnd, forMainFrameOnly: false, in: signalsWorld))
    }

    /// Whether a user script is this one, not a feature's.
    public static func isPageSignalScript(_ script: WKUserScript) -> Bool { script.source == signalsScript }

    func soundChanged(_ playing: Bool, in frame: WKFrameInfo) {
        if playing {
            soundFrame = frame
            playingSound = true
            return
        }
        // One element stopped; another, maybe in another frame, may still play.
        Task { [weak self] in
            guard let self else { return }
            let state = await webView.requestMediaPlaybackState()
            playingSound = state == .playing
        }
    }

    /// Pauses what plays, or resumes what played last. Returns whether it plays now.
    @discardableResult
    public func playOrPauseMedia() async -> Bool {
        switch await webView.requestMediaPlaybackState() {
        case .playing:
            webView.pauseAllMediaPlayback(completionHandler: nil)
            playingSound = false
            return false
        case .suspended:
            webView.setAllMediaPlaybackSuspended(false, completionHandler: nil)
            return true
        default:
            guard let frame = soundFrame else { return false }
            return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                webView.callAsyncJavaScript(
                    "return window.__koruResumeMedia ? window.__koruResumeMedia() : false",
                    arguments: [:], in: frame, in: Self.signalsWorld
                ) { result in
                    MainActor.assumeIsolated {
                        continuation.resume(returning: (try? result.get()) as? Bool ?? false)
                    }
                }
            }
        }
    }

    // MARK: Back and forward history

    /// The pages behind and ahead of the current one, nearest first, for the menu on Back and Forward.
    public var historyEntries: (back: [BackForwardItem], forward: [BackForwardItem]) {
        let list = webView.backForwardList
        func pages(_ items: [WKBackForwardListItem]) -> [(title: String, url: URL)] {
            items.map { ($0.title ?? "", $0.url) }
        }
        return BackForwardMenu.entries(back: pages(Array(list.backList.reversed())), forward: pages(list.forwardList))
    }

    /// Goes `offset` pages back (negative) or forward. False when there is no such page.
    @discardableResult
    public func go(by offset: Int) -> Bool {
        guard offset != 0, let item = webView.backForwardList.item(at: offset) else { return false }
        webView.go(to: item)
        return true
    }
}
