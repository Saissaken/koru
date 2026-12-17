import Foundation
import Testing
@testable import BrowserCore

@Suite struct PasteAndGoTests {
    @Test(arguments: [
        ("  https://example.com/a?b=c \n", "https://example.com/a?b=c"),
        ("apple.com", "apple.com"),
        ("<https://example.com/very/long\n/path>", "<https://example.com/very/long\n/path>"),
        ("best   coffee\nin\tBuenos Aires", "best coffee in Buenos Aires"),
        ("\"an exact phrase\"", "\"an exact phrase\""),
    ])
    func opens(clipboard: String, expected: String) {
        #expect(PasteAndGo.text(from: clipboard) == expected)
    }

    @Test func wrappedAddressStillOpens() {
        let text = PasteAndGo.text(from: "<https://example.com/very/long\n/path>")
        #expect(AddressInput.resolve(text ?? "") == .url(URL(string: "https://example.com/very/long/path")!))
    }

    @Test func nothingToOpen() {
        #expect(PasteAndGo.text(from: nil) == nil)
        #expect(PasteAndGo.text(from: " \n\t") == nil)
        #expect(PasteAndGo.text(from: String(repeating: "a", count: PasteAndGo.maxLength + 1)) == nil)
        #expect(PasteAndGo.text(from: String(repeating: "a", count: PasteAndGo.maxLength)) != nil)
    }
}
