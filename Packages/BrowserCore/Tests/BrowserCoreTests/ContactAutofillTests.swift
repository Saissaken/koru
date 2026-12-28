import Foundation
import Testing
@testable import BrowserCore

@Suite struct ContactAutofillTests {
    typealias Field = ContactAutofill.Field

    let card = ContactCard(givenName: "Ada", familyName: "Lovelace", organization: "Analytical Engines",
                           email: "ada@example.com", phone: "+44 20 7946 0000",
                           street: "12 St James's Square\nFlat 3", city: "London", region: "Greater London",
                           postalCode: "SW1Y 4JH", country: "United Kingdom", countryCode: "GB")

    @Test(arguments: [
        ("given-name", ContactAutofill.Kind.givenName),
        ("shipping family-name", .familyName),
        ("section-a billing street-address", .street),
        ("work email", .email),
        ("mobile tel", .phone),
        ("address-level2", .city),
        ("address-level1", .region),
        ("country-name", .country),
    ])
    func readsAutocomplete(attribute: String, kind: ContactAutofill.Kind) {
        #expect(ContactAutofill.kind(of: Field(index: 0, autocomplete: attribute)) == kind)
    }

    @Test(arguments: [
        ("first_name", ContactAutofill.Kind.givenName),
        ("lastName", .familyName),
        ("company_name", .organization),
        ("billing-zip", .postalCode),
        ("address_2", .addressLine2),
        ("street_address", .addressLine1),
        ("full-name", .name),
        ("email_address", .email),
        ("phone_number", .phone),
    ])
    func guessesFromName(name: String, kind: ContactAutofill.Kind) {
        #expect(ContactAutofill.kind(of: Field(index: 0, name: name)) == kind)
    }

    @Test func readsLabelsAndTypes() {
        #expect(ContactAutofill.kind(of: Field(index: 0, label: "Town / City")) == .city)
        #expect(ContactAutofill.kind(of: Field(index: 0, type: "email", name: "x1")) == .email)
        #expect(ContactAutofill.kind(of: Field(index: 0, type: "tel")) == .phone)
        #expect(ContactAutofill.kind(of: Field(index: 0, tag: "textarea", type: "", name: "address")) == .street)
    }

    @Test(arguments: [
        Field(index: 0, type: "password", name: "name"),
        Field(index: 0, type: "hidden", name: "email"),
        Field(index: 0, type: "search", name: "q"),
        Field(index: 0, name: "username"),
        Field(index: 0, name: "card_name"),
        Field(index: 0, autocomplete: "cc-name", name: "name"),
        Field(index: 0, autocomplete: "one-time-code"),
        Field(index: 0, name: "message"),
        Field(index: 0, name: "x7"),
    ])
    func leavesOtherFieldsAlone(field: Field) {
        #expect(ContactAutofill.kind(of: field) == nil)
    }

    @Test func turnedOffAutocompleteStillGuesses() {
        #expect(ContactAutofill.kind(of: Field(index: 0, autocomplete: "off", name: "city")) == .city)
        // Sites write made-up tokens to keep other browsers' autofill away.
        #expect(ContactAutofill.kind(of: Field(index: 0, type: "email", autocomplete: "nope", name: "email")) == .email)
    }

    @Test(arguments: [
        ("Country/Region", ContactAutofill.Kind?.some(.country)),
        ("Postal address", .addressLine1),
        ("billingFirstName", .givenName),
        ("billingfirstname", .givenName),
        ("Tel.", .phone),
        ("Ethnicity", nil),
        ("Hotel", nil),
        ("Statement", nil),
    ])
    func matchesWholeWords(label: String, kind: ContactAutofill.Kind?) {
        #expect(ContactAutofill.kind(of: Field(index: 0, label: label)) == kind)
    }

    @Test func numberFieldsTakeOnlyPostalCodes() {
        #expect(ContactAutofill.kind(of: Field(index: 0, type: "number", name: "phone")) == nil)
        #expect(ContactAutofill.kind(of: Field(index: 0, type: "number", name: "zip")) == .postalCode)
    }

    @Test func splitsWords() {
        #expect(ContactAutofill.tokens(in: "billingFirstName") == ["billing", "first", "name"])
        #expect(ContactAutofill.tokens(in: "address_line-2 (ZIP)") == ["address", "line", "2", "zip"])
    }

    @Test func fillsOnlyEmptyFields() {
        let fields = [
            Field(index: 0, autocomplete: "given-name"),
            Field(index: 1, autocomplete: "family-name", empty: false),
            Field(index: 2, type: "email"),
            Field(index: 3, name: "username"),
        ]
        let fills = ContactAutofill.fills(for: fields, card: card)
        #expect(fills == [.init(index: 0, values: ["Ada"]), .init(index: 2, values: ["ada@example.com"])])
    }

    @Test func streetFollowsTheForm() {
        let oneLine = ContactAutofill.fills(for: [Field(index: 0, autocomplete: "address-line1")], card: card)
        #expect(oneLine.first?.values == ["12 St James's Square, Flat 3"])
        let twoLines = ContactAutofill.fills(for: [Field(index: 0, autocomplete: "address-line1"),
                                                   Field(index: 1, autocomplete: "address-line2")], card: card)
        #expect(twoLines.map(\.values) == [["12 St James's Square"], ["Flat 3"]])
        let streetAndSecond = ContactAutofill.fills(for: [Field(index: 0, autocomplete: "street-address"),
                                                          Field(index: 1, autocomplete: "address-line2")], card: card)
        #expect(streetAndSecond.map(\.values) == [["12 St James's Square"], ["Flat 3"]])
        let box = ContactAutofill.fills(for: [Field(index: 0, tag: "textarea", type: "", autocomplete: "street-address")], card: card)
        #expect(box.first?.values == ["12 St James's Square\nFlat 3"])
    }

    @Test func countryMenusGetNameAndCode() {
        let fills = ContactAutofill.fills(for: [Field(index: 4, tag: "select", type: "", name: "country", empty: false),
                                                Field(index: 5, tag: "select", type: "", autocomplete: "country")], card: card)
        #expect(fills == [.init(index: 5, values: ["United Kingdom", "GB"])])
    }

    @Test func skipsWhatTheCardLacks() {
        let fields = [Field(index: 0, autocomplete: "organization"), Field(index: 1, autocomplete: "name")]
        let fills = ContactAutofill.fills(for: fields, card: ContactCard(familyName: "Hopper"))
        #expect(fills == [.init(index: 1, values: ["Hopper"])])
        #expect(ContactCard().isEmpty)
        #expect(!card.isEmpty)
    }

    @Test func readsTheScriptsAnswer() {
        let json = #"[{"index":0,"tag":"input","type":"email","autocomplete":"","name":"e","id":"","label":"Email","placeholder":"","empty":true}]"#
        #expect(ContactAutofill.fields(fromJSON: json) == [Field(index: 0, type: "email", name: "e", label: "Email")])
        #expect(ContactAutofill.fields(fromJSON: "not json").isEmpty)
        #expect(ContactAutofill.fields(fromJSON: nil).isEmpty)
        #expect(ContactAutofill.fillInput([.init(index: 2, values: ["a"])]) == #"[{"index":2,"values":["a"]}]"#)
    }

    /// JSB4-1: a page hid address and phone fields beside a visible name field, to get the whole
    /// card when the person filled their name. Only fields on screen, big enough, not see-through
    /// and not under something else are listed (the smoke test loads such a page).
    @Test func listsOnlyFieldsThePersonSees() {
        let script = ContactAutofill.collectScript
        #expect(script.contains("document.elementFromPoint"))
        #expect(script.contains("Number(s.opacity) < 0.1"))
        #expect(script.contains("r.width < 4 || r.height < 4"))
        #expect(script.contains("r.left >= innerWidth"))
    }
}
