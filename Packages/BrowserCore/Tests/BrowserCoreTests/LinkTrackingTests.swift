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

    @Test func aSiteCanKeepItsParameters() {
        let url = URL(string: "https://shop.example/item?utm_source=mail&id=7")!
        var store = SitePermissionStore()
        #expect(LinkTracking.stripped(url) { store.decision(.cleanLinks, for: $0) }?.absoluteString == "https://shop.example/item?id=7")
        store.set(.cleanLinks, .deny, for: "shop.example")
        #expect(LinkTracking.stripped(url) { store.decision(.cleanLinks, for: $0) } == nil, "turned off for this site")
        #expect(LinkTracking.stripped(URL(string: "https://other.example/?fbclid=1")!) { store.decision(.cleanLinks, for: $0) } != nil)
    }

    /// FUZZ-12: with every parameter gone but the empty piece of "&&", a bare "?" was left.
    @Test func emptyPiecesGoWithTheTracking() {
        #expect(LinkTracking.stripped(URL(string: "https://example.com/?fbclid=%26&&fbclid=x#y")!)?.absoluteString == "https://example.com/#y")
        #expect(LinkTracking.stripped(URL(string: "https://example.com/?fbclid=1&&a=b&")!)?.absoluteString == "https://example.com/?a=b")
        if let url = URL(string: "HTTPS://-a.com?fbclid=%26&&fbclid=x#y&&gm_H2=_0~D-&&yu=%"), let clean = LinkTracking.stripped(url) {
            #expect(clean.query == nil && clean.fragment == url.fragment)
        }
    }
}
