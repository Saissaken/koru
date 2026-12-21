import BrowserCore
import WebKit

/// `autofill.fromContacts`: fills the page's form with your Contacts card.
extension PageController {
    /// The fields of the form you're on, in the main frame. Runs in Koru's signals world, so the
    /// page can't see the script or the values before they're typed.
    public func contactFormFields() async -> [ContactAutofill.Field] {
        ContactAutofill.fields(fromJSON: await pageValue(ContactAutofill.collectScript, in: Self.signalsWorld, timeout: .seconds(5)))
    }

    /// Types the values into the fields `contactFormFields()` listed. Answers how many it filled.
    public func fillContactFields(_ fills: [ContactAutofill.Fill]) async -> Int {
        let answer = await pageValue(ContactAutofill.fillScript, arguments: ["input": ContactAutofill.fillInput(fills)],
                                     in: Self.signalsWorld, timeout: .seconds(5))
        return answer.flatMap { Int($0) } ?? 0
    }
}
