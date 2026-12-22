import Foundation
import Testing
@testable import BrowserCore

@Suite struct PageWatchConditionTests {
    @Test func readsPlainLanguage() {
        #expect(WatchCondition(nil) == .anyChange)
        #expect(WatchCondition("  ") == .anyChange)
        #expect(WatchCondition("any change") == .anyChange)
        #expect(WatchCondition("price drops") == .priceDrops)
        #expect(WatchCondition("the price goes down") == .priceDrops)
        #expect(WatchCondition("price goes up") == .priceRises)
        #expect(WatchCondition("price changes") == .priceChanges)
        #expect(WatchCondition("price below $80") == .priceBelow(80))
        #expect(WatchCondition("under 1,299.50") == .priceBelow(Decimal(string: "1299.50")!))
        #expect(WatchCondition("more than 20 EUR") == .priceAbove(20))
        #expect(WatchCondition("back in stock") == .backInStock)
        #expect(WatchCondition("it says \"Tickets on sale\"") == .textAppears("Tickets on sale"))
        #expect(WatchCondition("page mentions Berlin") == .textAppears("Berlin"))
        #expect(WatchCondition("a new episode is out") == .custom("a new episode is out"))
        #expect(!WatchCondition("a new episode is out").isStructured)
        #expect(WatchCondition("price below 80").isStructured)
    }

    @Test func wordsInsideOtherWordsDontCount() {
        // "under" in "thunderbolt" isn't "under 4".
        #expect(WatchCondition("thunderbolt 4 dock gets cheaper") == .priceDrops)
    }

    @Test func priceDropFiresOnlyDownward() {
        let old = "Cart $0.00\nBlue Kettle\n$89.99\nFree shipping"
        let cheaper = "Cart $0.00\nBlue Kettle\n$74.50\nFree shipping"
        let dearer = "Cart $0.00\nBlue Kettle\n$99.00\nFree shipping"
        let outcome = WatchCondition.priceDrops.evaluate(old: old, new: cheaper)
        #expect(outcome == .priceChanged(from: WatchPrice(amount: Decimal(string: "89.99")!, text: "$89.99"),
                                         to: WatchPrice(amount: Decimal(string: "74.50")!, text: "$74.50")))
        #expect(WatchCondition.priceDrops.evaluate(old: old, new: dearer) == nil)
        #expect(WatchCondition.priceRises.evaluate(old: old, new: dearer) != nil)
        #expect(WatchCondition.priceDrops.evaluate(old: old, new: old) == nil)
        // Without an earlier check there's nothing to compare with.
        #expect(WatchCondition.priceDrops.evaluate(old: "", new: cheaper) == nil)
    }

    @Test func priceBelowNeedsNoBaseline() {
        let page = "Flight to Lisbon\nfrom 79,00 €\nBook"
        #expect(WatchCondition.priceBelow(80).evaluate(old: "", new: page) == .priceReached(WatchPrice(amount: 79, text: "79,00 €")))
        #expect(WatchCondition.priceBelow(70).evaluate(old: "", new: page) == nil)
        #expect(WatchCondition.priceAbove(70).evaluate(old: "", new: page) != nil)
    }

    @Test func backInStock() {
        let soldOut = "Red Sneakers\n$120\nSold out"
        let back = "Red Sneakers\n$120\nAdd to cart"
        #expect(WatchCondition.backInStock.evaluate(old: soldOut, new: back) == .backInStock)
        #expect(WatchCondition.backInStock.evaluate(old: soldOut, new: soldOut) == nil)
        #expect(WatchCondition.backInStock.evaluate(old: back, new: back) == nil)
    }

    @Test func textAppearsOnce() {
        let rule = WatchCondition.textAppears("tickets on sale")
        #expect(rule.evaluate(old: "Coming soon", new: "Tickets on sale now") == .textAppeared("tickets on sale"))
        #expect(rule.evaluate(old: "Tickets on sale now", new: "Tickets on sale now") == nil)
    }

    @Test func anyChangeNamesANewLine() {
        #expect(WatchCondition.anyChange.evaluate(old: "Title\nOld line", new: "Title\nNew line") == .changed(sample: "New line"))
        #expect(WatchCondition.anyChange.evaluate(old: "Title", new: "Title") == nil)
        #expect(WatchCondition.anyChange.evaluate(old: "", new: "Title") == nil)
    }
}

@Suite struct PageTextTests {
    @Test func normalizesAndDropsClocks() {
        let raw = "  Hello   world \n\n10:42\n5 minutes ago\nUpdated 2 hours ago\nPrice\t$5 "
        #expect(PageWatchText.normalized(raw) == "Hello world\nPrice $5")
    }

    @Test func diffCountsRepeatedLines() {
        let diff = PageWatchDiff(old: "a\nb\nb", new: "a\nb\nc")
        #expect(diff.added == ["c"])
        #expect(diff.removed == ["b"])
        #expect(diff.summary() == "- b\n+ c\n")
        #expect(PageWatchDiff(old: "a", new: "a").isEmpty)
    }

    @Test func pricesInManyFormats() {
        let text = "Was US$1,299.99 now 1.099,00 € or £45 or 3 200 kr, CHF 12.5"
        #expect(WatchPriceScan.prices(in: text).map(\.amount) == ["1299.99", "1099", "45", "3200", "12.5"].map { Decimal(string: $0)! })
        #expect(WatchPriceScan.mainPrice(in: "Cart $0.00 then $19") == WatchPrice(amount: 19, text: "$19"))
        #expect(WatchPriceScan.prices(in: "Order 12345 shipped") == [])
    }
}

@Suite struct PageWatchListTests {
    let profile = UUID()
    let url = URL(string: "https://shop.example/kettle")!

    @Test func dueAndBackoff() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var watch = PageWatch(url: url, title: "Kettle", profileID: profile, condition: "price drops", everyMinutes: 30, createdAt: start)
        #expect(watch.isDue(at: start))
        watch.checked(text: "$10", title: nil, outcome: nil, at: start)
        #expect(!watch.isDue(at: start.addingTimeInterval(29 * 60)))
        #expect(watch.isDue(at: start.addingTimeInterval(30 * 60)))
        watch.failed(at: start)
        watch.failed(at: start)
        // Two failures: four times the interval.
        #expect(!watch.isDue(at: start.addingTimeInterval(119 * 60)))
        #expect(watch.isDue(at: start.addingTimeInterval(120 * 60)))
    }

    @Test func intervalStaysInRange() {
        #expect(PageWatch(url: url, title: "", profileID: profile, condition: nil, everyMinutes: 1).everyMinutes == 15)
        #expect(PageWatch(url: url, title: "", profileID: profile, condition: "", everyMinutes: 99_999).everyMinutes == 1440)
        #expect(PageWatch(url: url, title: "", profileID: profile, condition: " ").condition == nil)
    }

    /// Agents reach only the watches agents added; lists saved before the flag load as the user's.
    @Test func remembersWhoAddedIt() throws {
        let agents = PageWatch(url: url, title: "", profileID: profile, condition: nil, addedByAgent: true)
        let decoded = try JSONDecoder().decode(PageWatch.self, from: JSONEncoder().encode(agents))
        #expect(decoded.addedByAgent == true)
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(agents)) as? [String: Any])
        old["addedByAgent"] = nil
        let saved = try JSONDecoder().decode(PageWatch.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(saved.addedByAgent == nil)
        #expect(PageWatch(url: url, title: "", profileID: profile, condition: nil).addedByAgent == nil)
    }

    @Test func metConditionFinishesButAnyChangeKeepsGoing() {
        let now = Date()
        var priced = PageWatch(url: url, title: "Kettle", profileID: profile, condition: "price drops")
        priced.checked(text: "$5", title: "Kettle 2", outcome: .backInStock, at: now)
        #expect(priced.isFinished)
        #expect(priced.title == "Kettle 2")
        #expect(!priced.isDue(at: now.addingTimeInterval(86_400)))

        var any = PageWatch(url: url, title: "Kettle", profileID: profile, condition: nil)
        any.checked(text: "b", title: nil, outcome: .changed(sample: "b"), at: now)
        #expect(!any.isFinished)
        #expect(any.notifiedAt == now)
    }

    @Test func samePageAndConditionReplaces() {
        var list = PageWatchList()
        list.add(PageWatch(url: url, title: "A", profileID: profile, condition: "price drops"))
        list.add(PageWatch(url: url, title: "B", profileID: profile, condition: "price drops"))
        list.add(PageWatch(url: url, title: "C", profileID: profile, condition: "back in stock"))
        #expect(list.watches.map(\.title) == ["B", "C"])
        let removed = list.remove(list.watches[0].id)
        #expect(removed?.title == "B")
        #expect(list.watches.count == 1)
    }

    @Test func pruneForgetsGoneProfilesAndOldFinished() {
        let now = Date()
        var list = PageWatchList()
        var old = PageWatch(url: url, title: "Old", profileID: profile, condition: "x")
        old.finishedAt = now.addingTimeInterval(-8 * 86_400)
        list.add(old)
        list.add(PageWatch(url: url, title: "Gone", profileID: UUID(), condition: nil))
        list.add(PageWatch(url: url, title: "Kept", profileID: profile, condition: nil))
        list.prune(keeping: [profile], now: now)
        #expect(list.watches.map(\.title) == ["Kept"])
    }

    @Test func capsRunningWatches() {
        var list = PageWatchList()
        for index in 0..<PageWatchList.maxWatches {
            list.add(PageWatch(url: URL(string: "https://example.com/\(index)")!, title: "", profileID: profile, condition: nil))
        }
        let added = list.add(PageWatch(url: url, title: "", profileID: profile, condition: nil))
        #expect(!added)
    }
}

@Suite struct PageWatchRequestTests {
    @Test func conditionFromTypedText() {
        #expect(PageWatchRequest.condition(fromTyped: "watch price below 80") == "price below 80")
        #expect(PageWatchRequest.condition(fromTyped: "Watch this page for price drops") == "price drops")
        #expect(PageWatchRequest.condition(fromTyped: "notify me when it's back in stock") == "it's back in stock")
        #expect(PageWatchRequest.condition(fromTyped: "watch this page") == nil)
        #expect(PageWatchRequest.condition(fromTyped: "watch") == nil)
        #expect(PageWatchRequest.condition(fromTyped: "watchmaker") == nil)
        #expect(PageWatchRequest.condition(fromTyped: "github.com") == nil)
    }
}
