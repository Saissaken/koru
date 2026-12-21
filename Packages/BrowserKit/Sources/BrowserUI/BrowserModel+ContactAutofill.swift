import BrowserCore
import Contacts
import Foundation

/// `autofill.fromContacts`: fills the form you're on with your own Contacts card. The card is
/// read each time and never stored.
extension BrowserModel {
    static let contactAutofillCommands = [
        CommandRunner([.autofillFromContacts]) { model, _, _ in try await model.fillFromContacts() },
    ]

    func fillFromContacts() async throws -> CommandResult {
        guard let page = selectedPage else { throw CommandError.unavailable("No page is open.") }
        let fields = await page.contactFormFields()
        guard !fields.isEmpty else { return CommandResult(String(localized: "No form to fill on this page.")) }
        let card: ContactCard
        switch await MyContactCard.read() {
        case .card(let read): card = read
        case .notAllowed:
            throw CommandError.unavailable(String(localized: "Koru can't read Contacts. Allow it in System Settings > Privacy & Security > Contacts."))
        case .noCard:
            throw CommandError.unavailable(String(localized: "There's no card for you in Contacts. In Contacts, pick yours and choose Card > Make This My Card."))
        }
        let fills = ContactAutofill.fills(for: fields, card: card)
        let filled = fills.isEmpty ? 0 : await page.fillContactFields(fills)
        guard filled > 0 else { return CommandResult(String(localized: "Nothing on this form matches your card.")) }
        return CommandResult(String(localized: "Filled \(filled) fields from your card."))
    }
}

/// Your card in Contacts (the "Me" card), read on request.
enum MyContactCard {
    enum Answer: Sendable {
        case card(ContactCard)
        case notAllowed
        case noCard
    }

    /// Asks for access the first time; macOS shows its own prompt.
    static func read() async -> Answer {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if status == .notDetermined {
            let granted = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
            guard granted else { return .notAllowed }
        } else if status != .authorized {
            return .notAllowed
        }
        return await Task.detached(priority: .userInitiated) { fetch() }.value
    }

    private static func fetch() -> Answer {
        let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey,
                    CNContactEmailAddressesKey, CNContactPhoneNumbersKey, CNContactPostalAddressesKey] as [CNKeyDescriptor]
        guard let contact = try? CNContactStore().unifiedMeContactWithKeys(toFetch: keys) else { return .noCard }
        let address = contact.postalAddresses.first?.value
        let card = ContactCard(givenName: contact.givenName, familyName: contact.familyName,
                               organization: contact.organizationName,
                               email: contact.emailAddresses.first.map { String($0.value) } ?? "",
                               phone: preferredPhone(contact.phoneNumbers),
                               street: address?.street ?? "", city: address?.city ?? "", region: address?.state ?? "",
                               postalCode: address?.postalCode ?? "", country: address?.country ?? "",
                               countryCode: address?.isoCountryCode.uppercased() ?? "")
        return card.isEmpty ? .noCard : .card(card)
    }

    /// The mobile number when there is one: forms ask for the number that gets texts.
    private static func preferredPhone(_ numbers: [CNLabeledValue<CNPhoneNumber>]) -> String {
        let mobile = numbers.first { $0.label == CNLabelPhoneNumberMobile || $0.label == CNLabelPhoneNumberiPhone }
        return (mobile ?? numbers.first)?.value.stringValue ?? ""
    }
}
