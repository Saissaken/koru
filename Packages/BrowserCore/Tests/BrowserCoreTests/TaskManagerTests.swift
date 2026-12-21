import Foundation
import Testing
@testable import BrowserCore

@Suite struct TaskManagerTests {
    let first = UUID(), second = UUID(), third = UUID()
    let start = Date(timeIntervalSince1970: 1_000)

    var lines: [TaskManager.TabLine] {
        [.init(id: first, title: "Mail"), .init(id: second, title: "Video"), .init(id: third, title: "Docs")]
    }

    @Test func heaviestFirstAndAsleepLast() {
        var manager = TaskManager()
        let rows = manager.rows(tabs: lines, awake: [first, second], readings: [
            first: .init(process: 1, cpuTime: 1, memory: 100),
            second: .init(process: 2, cpuTime: 1, memory: 900),
        ], now: start)
        #expect(rows.map(\.id) == [second, first, third])
        #expect(rows.last?.isAsleep == true)
        #expect(rows.allSatisfy { $0.cpuPercent == nil })
    }

    @Test func processorShareBetweenReadings() {
        var manager = TaskManager()
        _ = manager.rows(tabs: lines, awake: [first, second, third], readings: [first: .init(process: 1, cpuTime: 10, memory: 1)], now: start)
        let rows = manager.rows(tabs: lines, awake: [first, second, third], readings: [first: .init(process: 1, cpuTime: 11, memory: 1)],
                                now: start.addingTimeInterval(2))
        #expect(rows.first?.cpuPercent == 50)
    }

    @Test func newProcessStartsOver() {
        var manager = TaskManager()
        _ = manager.rows(tabs: lines, awake: [first, second, third], readings: [first: .init(process: 1, cpuTime: 10, memory: 1)], now: start)
        let rows = manager.rows(tabs: lines, awake: [first, second, third], readings: [first: .init(process: 1, cpuTime: 2, memory: 1)],
                                now: start.addingTimeInterval(2))
        #expect(rows.first?.cpuPercent == nil)
    }

    @Test func sharedProcessesSaySo() {
        var manager = TaskManager()
        let rows = manager.rows(tabs: lines, awake: [first, second, third], readings: [
            first: .init(process: 7, cpuTime: 1, memory: 50),
            second: .init(process: 7, cpuTime: 1, memory: 50),
            third: .init(process: 8, cpuTime: 1, memory: 10),
        ], now: start)
        #expect(rows.first { $0.id == first }?.sharedWith == 1)
        #expect(rows.first { $0.id == third }?.sharedWith == 0)
    }

    @Test func texts() {
        #expect(TaskManager.cpuText(nil) == "—")
        #expect(TaskManager.cpuText(37.2) == "37%")
        #expect(TaskManager.cpuText(0.44) == "0.4%")
        #expect(TaskManager.memoryText(nil) == "—")
    }

    @Test func awakeWithoutReadingIsNotAsleep() {
        var manager = TaskManager()
        let rows = manager.rows(tabs: lines, awake: [first], readings: [:], now: start)
        #expect(rows.first?.id == first)
        #expect(rows.first?.isAsleep == false)
        #expect(rows.first?.memoryBytes == nil)
    }

    @Test func tiesKeepSidebarOrder() {
        var manager = TaskManager()
        let same = TaskManager.Reading(process: 7, cpuTime: 1, memory: 50)
        let rows = manager.rows(tabs: lines, awake: [first, second, third],
                                readings: [first: same, second: same, third: same], now: start)
        #expect(rows.map(\.id) == [first, second, third])
    }
}
