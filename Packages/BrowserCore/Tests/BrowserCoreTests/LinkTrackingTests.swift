import BrowserCore
import Foundation
import Testing

struct LinkTrackingTests {
    @Test func removesClickIdsAndCampaignTags() {
        let url = URL(string: "https://example.com/shop?id=42&utm_source=news&UTM_Campaign=x&fbclid=abc&gclid=def#reviews")!
        #expect(LinkTracking.stripped(url)?.absoluteString == "https://example.com/shop?id=42#reviews")
    }

    @Test func dropsTheQuestionMarkWhenNothingIsLeft() {
        let url = URL(string: "https://example.com/?utm_source=x&fbclid=y")!
        #expect(LinkTracking.stripped(url)?.absoluteString == "https://example.com/")
    }

    @Test func leavesCleanAddressesAlone() {
        #expect(LinkTracking.stripped(URL(string: "https://example.com/search?q=utm_source")!) == nil)
        #expect(LinkTracking.stripped(URL(string: "https://example.com/")!) == nil)
        #expect(LinkTracking.stripped(URL(string: "https://example.com/?source=a&campaign=b")!) == nil)
    }

    @Test func keepsTheEncodingOfOtherParameters() {
        let url = URL(string: "https://example.com/?q=a%20b%26c&next=%2Fhome&msclkid=1")!
        #expect(LinkTracking.stripped(url)?.absoluteString == "https://example.com/?q=a%20b%26c&next=%2Fhome")
    }

    @Test func onlyWebAddresses() {
        #expect(LinkTracking.stripped(URL(string: "mailto:a@example.com?utm_source=x")!) == nil)
        #expect(LinkTracking.stripped(URL(string: "file:///tmp/a.html?fbclid=1")!) == nil)
    }

    @Test func emptyValuesAndRepeatedNamesGoToo() {
        let url = URL(string: "http://example.com/a?fbclid&x=1&fbclid=2")!
        #expect(LinkTracking.stripped(url)?.absoluteString == "http://example.com/a?x=1")
    }
}
