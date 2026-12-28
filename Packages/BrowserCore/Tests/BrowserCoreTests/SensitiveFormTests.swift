import Foundation
import Testing
@testable import BrowserCore

@Suite struct SensitiveFormTests {
    typealias Field = SensitiveForm.Field

    @Test func cardFieldsMakeAPaymentForm() {
        #expect(SensitiveForm.kind(of: [Field(autocomplete: "cc-number")]) == .payment)
        #expect(SensitiveForm.kind(of: [Field(autocomplete: "section-checkout billing cc-csc")]) == .payment)
        #expect(SensitiveForm.kind(of: [Field(autocomplete: "CC-EXP")]) == .payment)
        #expect(SensitiveForm.kind(of: [Field(name: "card-number")]) == .payment)
        #expect(SensitiveForm.kind(of: [Field(id: "cardNumber")]) == .payment)
        #expect(SensitiveForm.kind(of: [Field(name: "cvv")]) == .payment)
        #expect(SensitiveForm.kind(of: [Field(name: "credit_card")]) == .payment)
        // A payment form that also asks for a password is still a payment form.
        #expect(SensitiveForm.kind(of: [Field(type: "password"), Field(autocomplete: "cc-number")]) == .payment)
    }

    @Test func passwordsAndCodesMakeASignInForm() {
        #expect(SensitiveForm.kind(of: [Field(type: "email", name: "email"), Field(type: "password", name: "pass")]) == .signIn)
        #expect(SensitiveForm.kind(of: [Field(type: "PASSWORD")]) == .signIn)
        #expect(SensitiveForm.kind(of: [Field(autocomplete: "username current-password")]) == .signIn)
        #expect(SensitiveForm.kind(of: [Field(autocomplete: "one-time-code", name: "code")]) == .signIn)
    }

    /// AGT4-2: hosted card fields are the payment provider's frames, so the page's own form holds
    /// no card field. Its frames still make it a payment form.
    @Test func hostedCardFieldsMakeAPaymentForm() {
        typealias Frame = SensitiveForm.Frame
        #expect(SensitiveForm.kind(of: [], frames: [Frame(host: "js.stripe.com")]) == .payment)
        #expect(SensitiveForm.kind(of: [Field(type: "email")], frames: [Frame(host: "checkoutshopper-live.adyen.com")]) == .payment)
        #expect(SensitiveForm.kind(of: [], frames: [Frame(host: "assets.braintreegateway.com", name: "braintree-hosted-field-number")]) == .payment)
        #expect(SensitiveForm.kind(of: [], frames: [Frame(host: "pay.shop.example", title: "Secure card payment input frame")]) == .payment)
        #expect(SensitiveForm.kind(of: [], frames: [Frame(host: "www.paypal.com", name: "paypal-button")]) == .payment)
        // A look-alike host is not the provider, and other frames ask nothing.
        #expect(SensitiveForm.kind(of: [], frames: [Frame(host: "notstripe.com")]) == nil)
        #expect(SensitiveForm.kind(of: [], frames: [Frame(host: "www.youtube.com", title: "Video")]) == nil)
    }

    /// AGT4-2: a one-time code field that doesn't say `autocomplete="one-time-code"` still signs in.
    @Test func codeFieldsByNameMakeASignInForm() {
        #expect(SensitiveForm.kind(of: [Field(name: "otp")]) == .signIn)
        #expect(SensitiveForm.kind(of: [Field(id: "verification-code")]) == .signIn)
        #expect(SensitiveForm.kind(of: [Field(name: "mfa_code")]) == .signIn)
        #expect(SensitiveForm.kind(of: [Field(name: "two_factor_token")]) == .signIn)
    }

    @Test func readsTheFramesOfThePagesAnswer() {
        let answer = JSONValue.object([
            "ok": .bool(true), "site": .string("shop.example"), "fields": .array([]),
            "frames": .array([.object(["host": .string("js.stripe.com"), "name": .string("__privateStripeFrame3"), "title": .string("")])]),
        ])
        #expect(SensitiveForm(answer: answer) == SensitiveForm(kind: .payment, site: "shop.example"))
    }

    /// The page script asks about a click outside any form too (a checkout or sign-in a script sends),
    /// and reports the frames around it.
    @Test func thePageScriptLooksPastForms() {
        #expect(PageAction.script.contains("const boxAround"))
        #expect(PageAction.script.contains("{ fields, frames, site: location.hostname }"))
    }

    @Test func otherFormsAskNothing() {
        #expect(SensitiveForm.kind(of: []) == nil)
        #expect(SensitiveForm.kind(of: [Field(type: "search", name: "q")]) == nil)
        #expect(SensitiveForm.kind(of: [Field(type: "email", autocomplete: "email"), Field(name: "message")]) == nil)
        #expect(SensitiveForm.kind(of: [Field(autocomplete: "off", name: "discount")]) == nil)
    }

    @Test func readsThePagesAnswer() {
        let answer = JSONValue.object([
            "ok": .bool(true),
            "site": .string("shop.example"),
            "fields": .array([
                .object(["type": .string("text"), "autocomplete": .string("cc-number"), "name": .string("n"), "id": .string("")]),
            ]),
        ])
        #expect(SensitiveForm(answer: answer) == SensitiveForm(kind: .payment, site: "shop.example"))
        #expect(SensitiveForm(answer: .object(["ok": .bool(true), "fields": .array([])])) == nil)
        #expect(SensitiveForm(answer: .object(["ok": .bool(false), "error": .string("Nothing visible")])) == nil)
        #expect(SensitiveForm(answer: nil) == nil)
    }

    @Test func refusalSaysTheUserRefused() {
        let form = SensitiveForm(kind: .signIn, site: "bank.example")
        #expect(form.refusal.hasPrefix("Refused by the user"))
        #expect(form.refusal.contains("bank.example"))
    }

    @Test func onlyActionsThatMaySendAskThePage() throws {
        func decoded(_ text: String?) throws -> JSONValue {
            try JSONDecoder().decode(JSONValue.self, from: Data(try #require(text).utf8))
        }
        let click = try decoded(PageAction.click(PageTarget(match: "Pay"), trusted: true).sendsInput(element: "e4"))
        #expect(click["action"] == .string("sends"))
        #expect(click["via"] == .string("click"))
        #expect(click["target"]?["ref"] == .string("e4"))

        let typed = try decoded(PageAction.type(text: "secret", target: nil, clear: true, submit: true, trusted: true).sendsInput(element: nil))
        #expect(typed["via"] == .string("type"))
        #expect(typed["text"] == nil)

        let enter = try decoded(PageAction.press(try #require(PageKey(parsing: "Enter")), target: nil).sendsInput(element: nil))
        #expect(enter["via"] == .string("press"))
        #expect(enter["key"]?["key"] == .string("Enter"))

        #expect(PageAction.type(text: "x", target: nil, clear: true, submit: false, trusted: true).sendsInput(element: nil) == nil)
        #expect(PageAction.press(try #require(PageKey(parsing: "Tab")), target: nil).sendsInput(element: nil) == nil)
        #expect(PageAction.scroll(direction: .down, amount: nil, target: nil).sendsInput(element: nil) == nil)
        #expect(PageAction.script.contains("case 'sends'"))
    }
}

/// AGT4-1: an agent that sends a sign-in form in a loop, or many at once, gets one question at a
/// time and none for a minute after a no.
@Suite struct SensitiveFormQuestionsTests {
    @Test func oneQuestionAtATime() {
        var questions = SensitiveFormQuestions()
        #expect(questions.refusal() == nil)
        questions.begin()
        #expect(questions.refusal()?.contains("already asking") == true)
        questions.end(allowed: true)
        #expect(questions.refusal() == nil)
    }

    @Test func aNoKeepsAgentsQuietForAMinute() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var questions = SensitiveFormQuestions()
        questions.begin()
        questions.end(allowed: false, now: start)
        #expect(questions.refusal(now: start.addingTimeInterval(1))?.hasPrefix("Refused") == true)
        #expect(questions.refusal(now: start.addingTimeInterval(59))?.hasPrefix("Refused") == true)
        #expect(questions.refusal(now: start.addingTimeInterval(SensitiveFormQuestions.quietAfterNo + 1)) == nil)
    }
}
