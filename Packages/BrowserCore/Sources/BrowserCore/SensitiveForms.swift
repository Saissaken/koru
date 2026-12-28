import Foundation

/// A payment or sign-in form an agent's page tool is about to send. Koru asks the person first
/// (security audit AGT-3): a page can tell an agent to buy something or to sign in somewhere,
/// and only the person should say yes to that. `PageAction.sendsInput(element:)` asks the page
/// which form an action would send; this reads the answer. Pure, so it is checked on Linux.
public struct SensitiveForm: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case payment
        case signIn
    }

    /// One field of the form, as the page declares it. Never its value.
    public struct Field: Equatable, Sendable {
        public var type: String
        public var autocomplete: String
        public var name: String
        public var id: String

        public init(type: String = "text", autocomplete: String = "", name: String = "", id: String = "") {
            self.type = type
            self.autocomplete = autocomplete
            self.name = name
            self.id = id
        }

        init?(_ json: JSONValue) {
            guard case .object = json else { return nil }
            self.init(type: json["type"]?.stringValue ?? "", autocomplete: json["autocomplete"]?.stringValue ?? "",
                      name: json["name"]?.stringValue ?? "", id: json["id"]?.stringValue ?? "")
        }

        /// The `autocomplete` attribute's tokens, like `section-a billing cc-number`.
        var tokens: [String] {
            autocomplete.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        }

        /// Name and id in lower case, letters and digits only: `card-number` and `cardNumber` read the same.
        var words: [String] {
            [name, id].map { String($0.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }) }
        }
    }

    /// A frame inside the form, or inside the box around a button outside any form. Hosted card
    /// fields (Stripe, Adyen, Braintree…) are frames of the payment provider: the page's own form
    /// then holds no card field at all (AGT4-2).
    public struct Frame: Equatable, Sendable {
        public var host: String
        public var name: String
        public var title: String

        public init(host: String = "", name: String = "", title: String = "") {
            self.host = host
            self.name = name
            self.title = title
        }

        init?(_ json: JSONValue) {
            guard case .object = json else { return nil }
            self.init(host: json["host"]?.stringValue ?? "", name: json["name"]?.stringValue ?? "", title: json["title"]?.stringValue ?? "")
        }

        /// A payment provider's frame, by its host or by what its name and title say.
        var takesPayment: Bool {
            let host = host.lowercased()
            if SensitiveForm.paymentHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return true }
            let text = String((name + " " + title).lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
            return SensitiveForm.frameWords.contains { text.contains($0) }
        }
    }

    public var kind: Kind
    /// The host of the frame that holds the form, for the question.
    public var site: String

    public init(kind: Kind, site: String) {
        self.kind = kind
        self.site = site
    }

    /// Reads the page's answer to `sendsInput`: nil when the action sends no form, or a form
    /// that is neither a payment nor a sign-in form.
    public init?(answer: JSONValue?) {
        guard case .array(let list)? = answer?["fields"] else { return nil }
        let frames: [Frame] = if case .array(let found)? = answer?["frames"] { found.compactMap { Frame($0) } } else { [] }
        guard let kind = Self.kind(of: list.compactMap { Field($0) }, frames: frames) else { return nil }
        self.init(kind: kind, site: answer?["site"]?.stringValue ?? "")
    }

    /// Name and id fragments of card fields on forms that don't say `autocomplete="cc-…"`.
    static let cardWords = ["cardnumber", "ccnumber", "ccnum", "creditcard", "cardnum", "cvc", "cvv", "csc", "securitycode", "cardexp", "ccexp"]

    /// Name and id fragments of one-time code fields on forms that don't say `autocomplete="one-time-code"`.
    static let codeWords = ["otp", "onetimecode", "onetimepassword", "verificationcode", "verifycode", "mfacode", "2facode",
                            "twofactor", "authcode", "authenticationcode", "passcode"]

    /// Sites whose frames hold hosted card fields or payment buttons, and their subdomains.
    static let paymentHosts = ["stripe.com", "braintreegateway.com", "braintree-api.com", "adyen.com", "checkout.com",
                               "squareup.com", "squarecdn.com", "shopifycs.com", "recurly.com", "mollie.com", "paypal.com",
                               "klarna.com", "worldpay.com", "cybersource.com", "authorize.net", "chargebee.com",
                               "paddle.com", "razorpay.com", "affirm.com", "afterpay.com"]

    /// What a hosted card field's frame says in its name or title, like Stripe's "Secure card payment input frame".
    static let frameWords = ["card", "payment", "cvc", "cvv", "hostedfield"]

    /// A payment form if any field or frame takes a card, else a sign-in form if any field takes a
    /// password or a one-time code. Nil for other forms.
    public static func kind(of fields: [Field], frames: [Frame] = []) -> Kind? {
        let payment = fields.contains { field in
            field.tokens.contains { $0.hasPrefix("cc-") } || field.words.contains { word in cardWords.contains { word.contains($0) } }
        }
        if payment || frames.contains(where: \.takesPayment) { return .payment }
        let signIn = fields.contains { field in
            field.type.lowercased() == "password" || field.tokens.contains { $0 == "current-password" || $0 == "one-time-code" }
                || field.words.contains { word in codeWords.contains { word.contains($0) } }
        }
        return signIn ? .signIn : nil
    }

    /// What the agent's tool answers when the person says no.
    public var refusal: String {
        switch kind {
        case .payment: "Refused by the user: they didn't allow sending this payment form on \(site). Don't try again; ask them to do it."
        case .signIn: "Refused by the user: they didn't allow sending this sign-in form on \(site). Don't try again; ask them to do it."
        }
    }
}

/// When Koru may ask the person about an agent's payment or sign-in form (AGT4-1). One question
/// at a time, so agents can't stack them, and none for a minute after a no, so an agent a page
/// told to insist can't keep the question in front of the person until a stray Return or click.
public struct SensitiveFormQuestions: Equatable, Sendable {
    public static let quietAfterNo: TimeInterval = 60

    public private(set) var isAsking = false
    private var quietUntil = Date.distantPast

    public init() {}

    /// Why the agent's send is refused without asking, or nil when Koru may ask now.
    public func refusal(now: Date = Date()) -> String? {
        if isAsking { return "Koru is already asking the user about another form. Wait for their answer, then try again." }
        if now < quietUntil { return "Refused: the user just said no to sending a form for an agent. Don't try again; ask them to do it." }
        return nil
    }

    public mutating func begin() { isAsking = true }

    public mutating func end(allowed: Bool, now: Date = Date()) {
        isAsking = false
        if !allowed { quietUntil = now.addingTimeInterval(Self.quietAfterNo) }
    }
}
