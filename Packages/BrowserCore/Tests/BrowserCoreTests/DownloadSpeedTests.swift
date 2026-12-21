import Foundation
import Testing
@testable import BrowserCore

@Suite struct DownloadSpeedTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private let id = UUID()

    private func running(_ received: Int64, of total: Int64?) -> DownloadList {
        var list = DownloadList()
        list.add(Download(id: id, fileName: "big.zip"))
        list.progress(id, received: received, total: total)
        return list
    }

    @Test func noEstimateUntilTwoReports() throws {
        var meter = DownloadSpeedometer()
        let list = running(0, of: 40_000_000)
        meter.record(list, at: start)
        #expect(meter.bytesPerSecond(id) == nil)
        let item = try #require(list.item(id))
        #expect(meter.timeLeft(for: item, at: start.addingTimeInterval(3)) == nil)
    }

    @Test func timeLeftFromSteadySpeed() throws {
        var meter = DownloadSpeedometer()
        var list = running(0, of: 40_000_000)
        meter.record(list, at: start)
        list.progress(id, received: 1_000_000, total: 40_000_000)
        meter.record(list, at: start.addingTimeInterval(1))
        #expect(meter.bytesPerSecond(id) == 1_000_000)
        // 39 MB at 1 MB/s: 39 s, shown as 40 s.
        let item = try #require(list.item(id))
        #expect(meter.timeLeft(for: item, at: start.addingTimeInterval(2)) == 40)
        // Nothing came in for a while: it stalled, so no promise.
        #expect(meter.timeLeft(for: item, at: start.addingTimeInterval(6)) == nil)
    }

    @Test func roundsToMinutesPastAMinute() {
        #expect(DownloadSpeedometer.rounded(61) == 120)
        #expect(DownloadSpeedometer.rounded(600) == 600)
        #expect(DownloadSpeedometer.rounded(1) == 5)
        #expect(DownloadSpeedometer.rounded(12) == 15)
    }

    @Test func oneBurstMovesTheRateOnlyALittle() {
        var meter = DownloadSpeedometer()
        var list = running(0, of: 100_000_000)
        meter.record(list, at: start)
        list.progress(id, received: 1_000_000, total: nil)
        meter.record(list, at: start.addingTimeInterval(1))
        // A burst of 11 MB in one second moves a 1 MB/s rate a fifth of the way.
        list.progress(id, received: 12_000_000, total: nil)
        meter.record(list, at: start.addingTimeInterval(2))
        #expect(abs((meter.bytesPerSecond(id) ?? 0) - 3_000_000) < 1)
    }

    @Test func reportsCloseTogetherWaitForTheNextOne() {
        var meter = DownloadSpeedometer()
        var list = running(0, of: 10_000_000)
        meter.record(list, at: start)
        list.progress(id, received: 500, total: nil)
        meter.record(list, at: start.addingTimeInterval(0.1))
        #expect(meter.bytesPerSecond(id) == nil)
        list.progress(id, received: 2_000_000, total: nil)
        meter.record(list, at: start.addingTimeInterval(2))
        // Measured from the first report, not the skipped one.
        #expect(meter.bytesPerSecond(id) == 1_000_000)
    }

    @Test func startingOverMeasuresAgainAndEndedOnesAreForgotten() throws {
        var meter = DownloadSpeedometer()
        var list = running(5_000_000, of: 10_000_000)
        meter.record(list, at: start)
        list.progress(id, received: 6_000_000, total: nil)
        meter.record(list, at: start.addingTimeInterval(1))
        #expect(meter.bytesPerSecond(id) != nil)

        list.cancel(id)
        list.restart(id, keepingBytes: false)
        list.progress(id, received: 100, total: 10_000_000)
        meter.record(list, at: start.addingTimeInterval(2))
        #expect(meter.bytesPerSecond(id) == nil)

        list.finish(id)
        meter.record(list, at: start.addingTimeInterval(3))
        #expect(meter.samples.isEmpty)
        let item = try #require(list.item(id))
        #expect(meter.timeLeft(for: item, at: start.addingTimeInterval(3)) == nil)
    }

    @Test func unknownSizeHasNoTimeLeft() throws {
        var meter = DownloadSpeedometer()
        var list = running(0, of: nil)
        meter.record(list, at: start)
        list.progress(id, received: 1_000_000, total: nil)
        meter.record(list, at: start.addingTimeInterval(1))
        #expect(meter.bytesPerSecond(id) == 1_000_000)
        let item = try #require(list.item(id))
        #expect(meter.timeLeft(for: item, at: start.addingTimeInterval(3)) == nil)
    }

    @Test func profileIsKeptAndOldListsStillLoad() throws {
        let profile = UUID()
        let item = Download(fileName: "a.pdf", profileID: profile)
        let data = try JSONEncoder().encode(DownloadList(items: [item]))
        #expect(try JSONDecoder().decode(DownloadList.self, from: data).items.first?.profileID == profile)

        // A list saved before downloads knew their profile.
        let encoded = try JSONEncoder().encode(Download(fileName: "b.pdf"))
        let object = try JSONSerialization.jsonObject(with: encoded)
        var old = try #require(object as? [String: Any])
        old.removeValue(forKey: "profileID")
        let oldData = try JSONSerialization.data(withJSONObject: old)
        let decoded = try JSONDecoder().decode(Download.self, from: oldData)
        #expect(decoded.profileID == nil)
    }
}
