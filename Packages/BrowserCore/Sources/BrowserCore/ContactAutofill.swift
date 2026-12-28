import Foundation

/// `autofill.fromContacts`: fills the form you're on with your own card from Contacts (the "Me"
/// card): name, email, phone, company and address. Koru reads the card each time you ask and
/// stores nothing: no copy of the card, no form data, no credit cards.
///
/// Pure, so matching fields is checked on Linux. WebEngine runs `collectScript` in Koru's own
/// world to list the form's fields, `fills(for:card:)` picks a value for each, and `fillScript`
/// types them in, firing the events pages listen for.
public enum ContactAutofill {
    /// What a form field can take from the card.
    public enum Kind: String, Sendable, CaseIterable {
        case name, givenName, familyName, organization, email, phone
        /// The whole street address, every line.
        case street
        case addressLine1, addressLine2, city, region, postalCode, country
    }

    /// A field of the form, as `collectScript` describes it.
    public struct Field: Sendable, Equatable, Decodable {
        /// Its place in the list the script keeps, so `fillScript` finds it again.
        public var index: Int
        /// `input`, `select` or `textarea`, lower-cased.
        public var tag: String
        public var type: String
        public var autocomplete: String
        public var name: String
        public var id: String
        public var label: String
        public var placeholder: String
        /// Nothing typed or chosen yet. Koru never overwrites what's there.
        public var empty: Bool

        public init(index: Int, tag: String = "input", type: String = "text", autocomplete: String = "", name: String = "",
                    id: String = "", label: String = "", placeholder: String = "", empty: Bool = true) {
            self.index = index
            self.tag = tag
            self.type = type
            self.autocomplete = autocomplete
            self.name = name
            self.id = id
            self.label = label
            self.placeholder = placeholder
            self.empty = empty
        }
    }

    /// One value to type into a field. A menu takes the first of `values` it has as an option.
    public struct Fill: Sendable, Equatable, Encodable {
        public var index: Int
        public var values: [String]
    }

    /// Input types that hold a name, an address or a number; never passwords, files or hidden fields.
    static let textTypes: Set<String> = ["", "text", "email", "tel", "number"]

    /// What kind of value a field wants: its `autocomplete` attribute first, then words in its
    /// name, id, label and placeholder. Nil for anything else, and for sign-in, search, payment
    /// and one-time-code fields, which Koru never fills.
    public static func kind(of field: Field) -> Kind? {
        let tag = field.tag.lowercased()
        let type = field.type.lowercased()
        guard tag == "select" || tag == "textarea" || textTypes.contains(type) else { return nil }
        let kind = declaredKind(field, type: type, tag: tag)
        // A number field drops anything but digits: a postal code may fit, a phone number won't.
        guard type != "number" || kind == .postalCode else { return nil }
        return kind
    }

    private static func declaredKind(_ field: Field, type: String, tag: String) -> Kind? {
        if let kind = autocompleteKind(field.autocomplete) { return kind }
        if autocompleteRefuses(field.autocomplete) { return nil }
        if type == "email" { return .email }
        if type == "tel" { return .phone }
        return guessedKind([field.name, field.id, field.label, field.placeholder].joined(separator: " "), isTextArea: tag == "textarea")
    }

    /// The values to type: one per empty field that wants something the card has.
    public static func fills(for fields: [Field], card: ContactCard) -> [Fill] {
        let kinds = fields.map { kind(of: $0) }
        let hasSecondLine = kinds.contains(.addressLine2)
        var fills: [Fill] = []
        for (field, kind) in zip(fields, kinds) {
            guard field.empty, let kind else { continue }
            let values = card.values(for: kind, joinLines: field.tag.lowercased() != "textarea", secondLineSeparate: hasSecondLine)
            guard let first = values.first, !first.isEmpty else { continue }
            fills.append(Fill(index: field.index, values: values))
        }
        return fills
    }

    // MARK: Matching

    /// `autocomplete` tokens: the last one names the field; `section-*`, `shipping`, `billing`,
    /// `home`, `work` and `mobile` only group fields.
    static func autocompleteKind(_ attribute: String) -> Kind? {
        guard let token = attribute.lowercased().split(separator: " ").last else { return nil }
        switch token {
        case "name": return .name
        case "given-name": return .givenName
        case "family-name": return .familyName
        case "organization": return .organization
        case "email": return .email
        case "tel", "tel-national": return .phone
        case "street-address": return .street
        case "address-line1": return .addressLine1
        case "address-line2": return .addressLine2
        case "address-level2": return .city
        case "address-level1": return .region
        case "postal-code": return .postalCode
        case "country", "country-name": return .country
        default: return nil
        }
    }

    /// An `autocomplete` token that names something else: the site said the field is for a
    /// sign-in, a payment or a code, which aren't on the card. Unknown tokens, which many sites
    /// write to keep other browsers' autofill away, count as `off`.
    static func autocompleteRefuses(_ attribute: String) -> Bool {
        guard let token = attribute.lowercased().split(separator: " ").last else { return false }
        return refusedTokens.contains(String(token)) || token.hasPrefix("cc-") || token.hasPrefix("transaction-")
    }

    static let refusedTokens: Set<String> = ["username", "current-password", "new-password", "one-time-code",
                                             "webauthn", "bday", "bday-day", "bday-month", "bday-year", "sex", "url",
                                             "photo", "impp", "language", "honorific-prefix", "honorific-suffix", "nickname"]

    /// Words that mean the field is for something else, checked first, anywhere in the text.
    static let refusedWords = ["user", "login", "password", "search", "query", "captcha", "coupon", "promo",
                               "card", "cvv", "cvc", "otp", "message", "comment", "subject"]

    /// Words for each kind, in the order they're tried: the more specific ones first, so
    /// `companyname` is a company, `fullname` isn't a last name and `country/region` is a country.
    /// A word matches a whole word of the field's text, or two words written together
    /// (`first name`, `firstName` and `first_name` are all `firstname`).
    static let words: [(kind: Kind, words: [String])] = [
        (.email, ["email", "emailaddress"]),
        (.phone, ["phone", "mobile", "cell", "telephone", "tel", "phonenumber"]),
        (.organization, ["company", "companyname", "organization", "organisation", "business"]),
        (.name, ["fullname", "yourname"]),
        (.givenName, ["firstname", "givenname", "fname", "forename", "first"]),
        (.familyName, ["lastname", "surname", "familyname", "lname", "last"]),
        (.addressLine2, ["address2", "addressline2", "line2", "apartment", "suite", "apt"]),
        (.postalCode, ["zip", "zipcode", "postcode", "postalcode"]),
        (.city, ["city", "town", "locality"]),
        (.country, ["country"]),
        (.region, ["state", "province", "region", "county"]),
        (.addressLine1, ["address1", "addressline1", "line1", "street", "address"]),
        (.name, ["name"]),
    ]

    /// Long words that also match inside a run of letters with no breaks, like `billingfirstname`.
    static let embeddedWords = ["firstname", "lastname", "familyname", "givenname", "fullname", "surname", "company",
                                "postcode", "postalcode", "zipcode", "country", "province", "telephone", "phonenumber",
                                "address", "email"]

    static func guessedKind(_ text: String, isTextArea: Bool) -> Kind? {
        let compact = text.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !compact.isEmpty, !refusedWords.contains(where: compact.contains) else { return nil }
        let tokens = tokens(in: text)
        let pairs = zip(tokens, tokens.dropFirst()).map { $0 + $1 }
        let present = Set(tokens + pairs)
        let matches = { (word: String) in
            present.contains(word) || (embeddedWords.contains(word) && compact.contains(word))
        }
        guard let kind = words.first(where: { $0.words.contains(where: matches) })?.kind else { return nil }
        // A big box for the address takes every line.
        return kind == .addressLine1 && isTextArea ? .street : kind
    }

    /// Lower-cased words, split at anything but letters and digits and where camelCase changes case.
    static func tokens(in text: String) -> [String] {
        var words: [String] = []
        var current = ""
        var previousWasLower = false
        for character in text {
            guard character.isLetter || character.isNumber else {
                if !current.isEmpty { words.append(current) }
                current = ""
                previousWasLower = false
                continue
            }
            if character.isUppercase, previousWasLower, !current.isEmpty {
                words.append(current)
                current = ""
            }
            current += character.lowercased()
            previousWasLower = character.isLowercase || character.isNumber
        }
        if !current.isEmpty { words.append(current) }
        return words
    }

    // MARK: Scripts

    /// Nothing typed or chosen: a menu counts as empty while its chosen option has no value or is
    /// a disabled placeholder, so a real first choice like a default country stays.
    static let isEmptyFunction = """
    const isEmpty = (e) => {
      if (e.tagName !== 'SELECT') return !e.value;
      const chosen = e.options[e.selectedIndex];
      return !chosen || !chosen.value || chosen.disabled;
    };
    """

    /// Lists the fields of the form with the focus, or of the whole page when nothing in a form
    /// has it, that show on screen, and keeps them for `fillScript`. Answers a JSON array of `Field`.
    public static let collectScript = """
    \(isEmptyFunction)
    const active = document.activeElement;
    const root = (active && active.form) || document;
    // Only fields the person can see on screen: a page can't hide fields (see-through, off screen,
    // a pixel wide, under something else) to get the card's other lines (JSB4-1).
    const visible = (e) => {
      const r = e.getBoundingClientRect();
      if (r.width < 4 || r.height < 4) return false;
      if (r.right <= 0 || r.bottom <= 0 || r.left >= innerWidth || r.top >= innerHeight) return false;
      if (getComputedStyle(e).visibility !== 'visible') return false;
      for (let n = e; n && n.nodeType === 1; n = n.parentElement) {
        const s = getComputedStyle(n);
        if (s.display === 'none' || Number(s.opacity) < 0.1) return false;
      }
      const x = Math.min(Math.max(r.left + r.width / 2, 0), innerWidth - 1);
      const y = Math.min(Math.max(r.top + r.height / 2, 0), innerHeight - 1);
      const hit = document.elementFromPoint(x, y);
      return !!hit && (hit === e || e.contains(hit) || Array.from(e.labels || []).some((l) => l.contains(hit)));
    };
    const labelOf = (e) => {
      const named = e.labels && e.labels.length ? Array.from(e.labels).map((l) => l.innerText).join(' ') : '';
      return (named || e.getAttribute('aria-label') || '').slice(0, 80);
    };
    const kept = [];
    const fields = [];
    for (const e of Array.from(root.querySelectorAll('input, select, textarea')).slice(0, 300)) {
      if (e.disabled || e.readOnly || !visible(e)) continue;
      const tag = e.tagName.toLowerCase();
      const empty = isEmpty(e);
      fields.push({
        index: kept.length, tag, type: tag === 'input' ? (e.getAttribute('type') || 'text').toLowerCase() : '',
        autocomplete: e.getAttribute('autocomplete') || '', name: e.getAttribute('name') || '',
        id: e.id || '', label: labelOf(e), placeholder: e.getAttribute('placeholder') || '', empty,
      });
      kept.push(e);
    }
    window.__koruContactFields = kept;
    return JSON.stringify(fields);
    """

    /// Types each `Fill` (the JSON array in `input`) into the field `collectScript` kept, the way
    /// a person would: the native setter, then `input` and `change`, so pages built with React or
    /// Vue see it. A menu takes the option whose value or text matches. Answers how many it filled.
    public static let fillScript = """
    \(isEmptyFunction)
    const fields = window.__koruContactFields || [];
    window.__koruContactFields = [];
    let count = 0;
    for (const fill of JSON.parse(input)) {
      const e = fields[fill.index];
      // Typed into, or changed by the page, while Contacts was asked.
      if (!e || !e.isConnected || !isEmpty(e)) continue;
      if (e.tagName === 'SELECT') {
        const wanted = fill.values.map((v) => v.toLowerCase());
        const option = Array.from(e.options).find((o) =>
          wanted.includes(o.value.toLowerCase()) || wanted.includes(o.text.trim().toLowerCase()));
        if (!option) continue;
        e.value = option.value;
      } else {
        const proto = e.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        Object.getOwnPropertyDescriptor(proto, 'value').set.call(e, fill.values[0]);
      }
      e.dispatchEvent(new Event('input', { bubbles: true }));
      e.dispatchEvent(new Event('change', { bubbles: true }));
      if (!isEmpty(e)) count += 1;
    }
    return String(count);
    """

    /// The `input` for `fillScript`.
    public static func fillInput(_ fills: [Fill]) -> String {
        JSONCoding.string(fills, or: "[]")
    }

    /// Reads `collectScript`'s answer; anything else is no fields.
    public static func fields(fromJSON json: String?) -> [Field] {
        guard let data = json?.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([Field].self, from: data)) ?? []
    }
}

/// The parts of your Contacts card Koru fills forms with. Read when you ask, never stored.
public struct ContactCard: Sendable, Equatable {
    public var givenName = ""
    public var familyName = ""
    public var organization = ""
    public var email = ""
    public var phone = ""
    /// Every line of the street address, as Contacts keeps it.
    public var street = ""
    public var city = ""
    public var region = ""
    public var postalCode = ""
    public var country = ""
    /// The two-letter code, like `AR`, which country menus often use as their value.
    public var countryCode = ""

    public init(givenName: String = "", familyName: String = "", organization: String = "", email: String = "",
                phone: String = "", street: String = "", city: String = "", region: String = "",
                postalCode: String = "", country: String = "", countryCode: String = "") {
        self.givenName = givenName
        self.familyName = familyName
        self.organization = organization
        self.email = email
        self.phone = phone
        self.street = street
        self.city = city
        self.region = region
        self.postalCode = postalCode
        self.country = country
        self.countryCode = countryCode
    }

    /// Nothing a form could use.
    public var isEmpty: Bool {
        [givenName, familyName, organization, email, phone, street, city, region, postalCode, country, countryCode]
            .allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var streetLines: [String] {
        street.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// The value for a kind of field. A text field gets the street on one line; the first line
    /// alone when the form has a field for the second one.
    func values(for kind: ContactAutofill.Kind, joinLines: Bool, secondLineSeparate: Bool) -> [String] {
        switch kind {
        case .name: return [[givenName, familyName].filter { !$0.isEmpty }.joined(separator: " ")]
        case .givenName: return [givenName]
        case .familyName: return [familyName]
        case .organization: return [organization]
        case .email: return [email]
        case .phone: return [phone]
        case .street:
            if !joinLines { return [streetLines.joined(separator: "\n")] }
            return [secondLineSeparate ? streetLines.first ?? "" : streetLines.joined(separator: ", ")]
        case .addressLine1:
            return [secondLineSeparate ? streetLines.first ?? "" : streetLines.joined(separator: ", ")]
        case .addressLine2: return [streetLines.dropFirst().joined(separator: ", ")]
        case .city: return [city]
        case .region: return [region]
        case .postalCode: return [postalCode]
        case .country: return [country, countryCode].filter { !$0.isEmpty }
        }
    }
}
