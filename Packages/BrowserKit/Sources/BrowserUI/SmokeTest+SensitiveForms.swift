#if DEBUG
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Forms a page builds to get past Koru's form rules: a checkout whose card fields are a payment
/// provider's frames, sign-in and checkout boxes a script sends without a form (AGT4-2), and fields
/// hidden from the person that Fill Form from My Card would fill (JSB4-1).
extension SmokeTest {
    static func checkSensitiveForms(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the form page") }
        let page = model.page(for: tab)
        let webView = page.webView
        webView.loadHTMLString(formsPage, baseURL: URL(string: "https://shop.example/"))
        try await waitUntil("the form page loads") { webView.title == "Forms" && !webView.isLoading }

        let cases: [(String, SensitiveForm.Kind?, String)] = [
            ("#pay", .payment, "a Pay button whose card fields are a provider's frame asks first"),
            ("#order", .payment, "a Place Order button outside any form, beside a card frame, asks first"),
            ("#signin", .signIn, "a sign-in button a script sends without a form asks first"),
            ("#verify", .signIn, "a code field named otp asks first"),
            ("#join", nil, "a newsletter box asks nothing"),
        ]
        for (selector, kind, what) in cases {
            let form = await page.sensitiveForm(sentBy: .click(PageTarget(selector: selector), trusted: false))
            try expect(form?.kind == kind, "\(what) (\(String(describing: form)))")
        }

        // Only fields the person sees are listed for Fill Form from My Card.
        let focused = await page.pageValue("""
        document.querySelector('#name').focus();
        return 'ok';
        """)
        try expect(focused == "ok", "the name field takes the focus")
        let listed = await page.contactFormFields().map(\.id)
        for id in ["see-through", "off-screen", "tiny", "covered", "clipped"] {
            try expect(!listed.contains(id), "Fill Form from My Card skips the field the page hides (\(id))")
        }
        if webView.bounds.width > 100, webView.bounds.height > 100 {
            try expect(listed.contains("name"), "Fill Form from My Card lists the field the person sees (\(listed))")
        }
        model.close(tab)
    }

    private static let formsPage = """
    <!doctype html><html><head><title>Forms</title></head><body style="margin:8px">
    <form id="contact">
      <label>Name <input id="name" autocomplete="name"></label>
      <input id="see-through" autocomplete="street-address" style="opacity:0">
      <input id="off-screen" autocomplete="postal-code" style="position:absolute;left:-9999px">
      <input id="tiny" autocomplete="tel" style="width:1px;height:1px;padding:0;border:0">
      <div style="position:relative"><input id="covered" autocomplete="organization">
        <div style="position:absolute;top:0;left:0;right:0;bottom:0;background:white"></div></div>
      <div style="height:0;overflow:hidden"><input id="clipped" autocomplete="country"></div>
    </form>
    <form><div><iframe src="about:blank" title="Secure card payment input frame"></iframe></div>
      <button id="pay" type="submit">Pay</button></form>
    <div><div><iframe src="about:blank" name="hosted-card-number"></iframe></div><div><button id="order">Place order</button></div></div>
    <div><input type="email"><input type="password"><span role="button" id="signin">Sign in</span></div>
    <form><input name="otp"><button id="verify">Verify</button></form>
    <div><input type="email" name="email"><button id="join">Join</button></div>
    </body></html>
    """
}
#endif
