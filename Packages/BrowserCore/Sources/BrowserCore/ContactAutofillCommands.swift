import Foundation

// Fill Form from My Card: forms filled from your own Contacts card (`ContactAutofill`).
extension CommandID {
    public static let autofillFromContacts: CommandID = "autofill.fromContacts"
}

extension CommandCatalog {
    static let contactAutofillCommands: [CommandDescriptor] = [
        .init(.autofillFromContacts, title: "Fill Form from My Card",
              summary: "Fills the form you're on with your card from Contacts: name, email, phone, company and address. Only empty fields you can see on screen; nothing is stored.",
              keywords: ["autofill", "form", "contacts", "address", "name", "email", "phone", "me card", "fill in"],
              symbol: "person.text.rectangle", availableToAgents: false),
    ]
}
