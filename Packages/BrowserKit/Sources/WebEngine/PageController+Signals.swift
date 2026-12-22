import BrowserCore
import WebKit

/// Receives what pages tell the window: the link under the pointer, sound starting or stopping,
/// and searches sent with a site's own search box.
final class PageSignalListener: NSObject, WKScriptMessageHandler {
    static let shared = PageSignalListener()

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let webView = message.webView, let page = AgentFrameListener.shared.pages.object(forKey: webView),
              let body = message.body as? [String: Any] else { return }
        if let link = body["link"] as? String {
            page.onLinkHover?(link.isEmpty ? nil : URL(string: link))
        } else if let link = body["menuLink"] as? String {
            page.menuLink = link.isEmpty ? nil : URL(string: link)
        } else if let fraction = body["scroll"] as? Double, message.frameInfo.isMainFrame, page.syncsScroll {
            page.onScrollFraction?(fraction)
        } else if let sound = body["sound"] as? Bool {
            page.soundChanged(sound, in: message.frameInfo)
        } else if let search = body["search"] as? [String: Any], message.frameInfo.isMainFrame {
            page.searchSubmitted(search, on: message.frameInfo.request.url ?? webView.url)
        }
    }
}

/// The link under the pointer, for the address at the bottom of the page, and under a right-click,
/// for Open Link Beside, whether the page makes sound, so the media keys and ⌘T control the tab
/// that played last, searches sent with the site's own search box (a GET form with one filled
/// text field), so ⌘T learns them, and how far down the page is, for split view's synced scrolling.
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
      document.addEventListener('contextmenu', (event) => post({ menuLink: linkUnder(event.target) }), true);

      // Synced scrolling, off until Koru turns it on: the main frame reports how far down it is,
      // at most once a frame, and doesn't report a place it was sent to, so two pages never
      // send each other back and forth.
      let syncing = false;
      let queued = false;
      let sentTo = null;
      const scrollRange = () => document.documentElement.scrollHeight - window.innerHeight;
      if (window.top === window) {
        window.addEventListener('scroll', () => {
          if (!syncing || queued) return;
          queued = true;
          requestAnimationFrame(() => {
            queued = false;
            if (sentTo !== null && Math.abs(window.scrollY - sentTo) <= 2) return;
            sentTo = null;
            const range = scrollRange();
            post({ scroll: range > 0 ? Math.min(Math.max(window.scrollY / range, 0), 1) : 0 });
          });
        }, { passive: true });
      }
      window.__koruScrollSync = (on) => { syncing = on; sentTo = null; };
      window.__koruScrollTo = (fraction) => {
        const range = scrollRange();
        if (!syncing || range <= 0) return;
        sentTo = Math.round(fraction * range);
        window.scrollTo({ top: sentTo, behavior: 'instant' });
      };

      let lastPlayed = null;
      const audible = (media) => !media.paused && !media.ended && !media.muted && media.volume > 0;
      const sound = (event) => {
        const media = event.target;
        if (!(media instanceof HTMLMediaElement)) return;
        if (audible(media)) { lastPlayed = media; post({ sound: true }); } else { post({ sound: false }); }
      };
      for (const type of ['playing', 'pause', 'ended', 'volumechange', 'emptied']) document.addEventListener(type, sound, true);

      // On window, bubbling: runs after the page's own handlers, so a form a script took over is
      // skipped, and only after a key or a click, so a page can't teach a search by itself.
      // Attributes, not form.action or form.elements: a field named "action" hides those.
      let lastInput = 0;
      const noteInput = (event) => { if (event.isTrusted) lastInput = Date.now(); };
      document.addEventListener('keydown', noteInput, true);
      document.addEventListener('pointerdown', noteInput, true);
      window.addEventListener('submit', (event) => {
        const form = event.target;
        if (window.top !== window || event.defaultPrevented || !(form instanceof HTMLFormElement)) return;
        if (Date.now() - lastInput > 1000) return;
        if ((form.getAttribute('method') || 'get').toLowerCase() !== 'get' || form.querySelector('input[type=password]')) return;
        const inputs = Array.from(form.querySelectorAll('input'));
        const typed = inputs.filter((input) => (input.type === 'search' || input.type === 'text') && input.name && input.value.trim());
        if (typed.length !== 1) return;
        // Hidden fields carry ids and tokens, not part of the site's search address.
        const hidden = new Set(inputs.filter((input) => input.type === 'hidden').map((input) => input.name));
        let action;
        try { action = new URL(form.getAttribute('action') || location.href, document.baseURI); } catch (e) { return; }
        action.search = '';
        action.hash = '';
        const fields = [];
        try {
          for (const [name, value] of new FormData(form, event.submitter || null)) {
            if (typeof value === 'string' && !hidden.has(name)) fields.push([name, value]);
          }
        } catch (e) { return; }
        post({ search: { action: action.href, fields, field: typed[0].name } });
      }, false);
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

    /// Starts or stops reporting scrolling, as `syncsScroll` says. Again after each load, since a
    /// new page starts with it off.
    func applyScrollSync() {
        webView.callAsyncJavaScript("if (window.__koruScrollSync) window.__koruScrollSync(on)", arguments: ["on": syncsScroll],
                                    in: nil, in: Self.signalsWorld, completionHandler: nil)
    }

    /// Scrolls to `fraction` of the way down the page, 0 to 1, without reporting it back. Only
    /// while `syncsScroll` is on.
    public func scroll(toFraction fraction: Double) {
        guard syncsScroll, fraction.isFinite else { return }
        webView.callAsyncJavaScript("if (window.__koruScrollTo) window.__koruScrollTo(fraction)",
                                    arguments: ["fraction": min(max(fraction, 0), 1)], in: nil, in: Self.signalsWorld, completionHandler: nil)
    }

    func searchSubmitted(_ body: [String: Any], on page: URL?) {
        guard let page, let action = (body["action"] as? String).flatMap(URL.init(string:)),
              let field = body["field"] as? String, let pairs = body["fields"] as? [[String]] else { return }
        let fields = pairs.compactMap { $0.count == 2 ? (name: $0[0], value: $0[1]) : nil }
        onSearchSubmit?(SearchFormSubmission(page: page, action: action, fields: fields, searchField: field))
    }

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

    // MARK: Mute

    /// Whether this Mac's WebKit can mute a page. Every macOS Koru runs on can; checked so a
    /// future WebKit without it shows an error instead of crashing.
    public static var canMute: Bool { WKWebView.instancesRespond(to: setPageMutedSelector) }

    private static let setPageMutedSelector = NSSelectorFromString("_setPageMuted:")
    /// WebKit's `_WKMediaAudioMuted`: sound only. The camera and microphone stay as they are.
    private static let audioMutedFlag: UInt = 1 << 0

    /// Silences everything the page plays, or lets it play sound again, the way Safari's speaker
    /// button does: in every frame and for Web Audio too, and the page can't see or undo it.
    /// There is no public API for this, so it uses the one Safari uses, if it's there.
    @discardableResult
    public func setMuted(_ mute: Bool) -> Bool {
        guard Self.canMute else { return false }
        // Keeps the camera and microphone bits the page already has.
        let getter = NSSelectorFromString("_mediaMutedState")
        let current = webView.responds(to: getter) ? (webView.value(forKey: "_mediaMutedState") as? NSNumber)?.uintValue ?? 0 : 0
        let next = mute ? current | Self.audioMutedFlag : current & ~Self.audioMutedFlag
        typealias SetMuted = @convention(c) (AnyObject, Selector, UInt) -> Void
        let implementation = webView.method(for: Self.setPageMutedSelector)
        unsafeBitCast(implementation, to: SetMuted.self)(webView, Self.setPageMutedSelector, next)
        muted = mute
        return true
    }

    // MARK: Back and forward history

    /// The pages behind and ahead of the current one, nearest first, for the menu on Back and Forward.
    public var historyEntries: (back: [BackForwardItem], forward: [BackForwardItem]) {
        let list = webView.backForwardList
        func pages(_ items: [WKBackForwardListItem]) -> [(title: String, url: URL)] {
            items.map { ($0.title ?? "", ErrorPageAddress.shown($0.url)) }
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
