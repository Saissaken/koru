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
        guard let kind = Self.kind(of: list.compactMap { Field($0) }) else { return nil }
        self.init(kind: kind, site: answer?["site"]?.stringValue ?? "")
    }

    /// Name and id fragments of card fields on forms that don't say `autocomplete="cc-…"`.
    static let cardWords = ["cardnumber", "ccnumber", "ccnum", "creditcard", "cardnum", "cvc", "cvv", "csc", "securitycode", "cardexp", "ccexp"]

    /// A payment form if any field takes a card, else a sign-in form if any takes a password or
    /// a one-time code. Nil for other forms.
    public static func kind(of fields: [Field]) -> Kind? {
        let payment = fields.contains { field in
            field.tokens.contains { $0.hasPrefix("cc-") } || field.words.contains { word in cardWords.contains { word.contains($0) } }
        }
        if payment { return .payment }
        let signIn = fields.contains { field in
            field.type.lowercased() == "password" || field.tokens.contains { $0 == "current-password" || $0 == "one-time-code" }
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
