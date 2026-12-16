// Koru's entry for DuckDuckGo Autoconsent (MPL-2.0). Bundled by scripts/update-autoconsent.sh
// into Packages/BrowserKit/Sources/CookieBanners/Resources/autoconsent.js.
//
// Runs in Koru's own script world, isolated from the page. Koru keeps the rules
// (autoconsent-rules.json) and sends each frame only those for its address, filtered in Swift
// (BrowserCore's CookieBannerRules), so no frame parses the rules of every site. The few rules
// that must call a page's own consent API ("eval" snippets from Autoconsent's fixed list) are
// sent to Koru, which runs them in the page. Results are reported for `cookieBanners.status`.
import AutoConsent from '../lib/web';
import type { ContentScriptMessage } from '../lib/messages';

declare const koruCookieBanners: { skippedSites: string[] } | undefined;
declare const webkit: { messageHandlers: Record<string, { postMessage(message: unknown): Promise<unknown> }> };

(() => {
    const handler = typeof webkit === 'object' ? webkit.messageHandlers?.koruCookieBanners : undefined;
    if (!handler || !/^https?:$/.test(location.protocol)) return;

    const mainFrame = window.top === window;
    const origins = location.ancestorOrigins;
    let topHost = location.hostname;
    if (!mainFrame && origins && origins.length > 0) {
        try {
            topHost = new URL(origins[origins.length - 1]).hostname;
        } catch {
            return;
        }
    }
    const site = topHost.toLowerCase().replace(/^www\./, '');
    const skipped = typeof koruCookieBanners === 'object' ? koruCookieBanners.skippedSites : [];
    if (skipped.some((s) => site === s || site.endsWith('.' + s))) return;

    const reported = new Set(['popupFound', 'optOutResult', 'autoconsentDone', 'autoconsentError']);
    let consent: AutoConsent | undefined;

    const send = async (message: ContentScriptMessage) => {
        if (message.type === 'eval') {
            let result = false;
            try {
                result = (await handler.postMessage({ type: 'eval', code: message.code })) === true;
            } catch {
                result = false;
            }
            await consent?.receiveMessageCallback({ type: 'evalResp', id: message.id, result });
            return;
        }
        if (!reported.has(message.type)) return;
        const m = message as { type: string; cmp?: string; result?: boolean; isCosmetic?: boolean };
        handler
            .postMessage({ type: m.type, site, cmp: m.cmp ?? null, result: m.result ?? null, isCosmetic: m.isCosmetic ?? null, mainFrame })
            .catch(() => {});
    };

    // Built first and initialized once the rules arrive, as Autoconsent's own standalone build
    // does: initializing from the constructor can reach its DOM helpers before they exist (WebKit,
    // document start). Without a config the constructor sends "init", which is ignored above.
    consent = new AutoConsent(send);
    handler
        .postMessage({ type: 'rules', url: location.href, mainFrame })
        .then((rules) => {
            consent?.initialize(
                {
                    enabled: true,
                    autoAction: 'optOut',
                    enablePrehide: true,
                    enableCosmeticRules: true,
                    enableGeneratedRules: true,
                    isMainWorld: false,
                    logs: { lifecycle: false, rulesteps: false, detectionsteps: false, evals: false, errors: false, messages: false, waits: false },
                },
                { autoconsent: [], compact: JSON.parse(rules as string) },
            );
        })
        .catch((error) => {
            (globalThis as { koruCookieBannersError?: string }).koruCookieBannersError = String(error);
        });
    // Visible only in Koru's script world; the smoke test reads its state.
    (globalThis as { koruAutoconsent?: AutoConsent }).koruAutoconsent = consent;
})();
