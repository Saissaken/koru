import Foundation
import Testing
@testable import BrowserCore

@Suite struct CrashReportTests {
    static let payload = #"""
    {
      "timeStampBegin": "2026-12-16 05:00:00 +0000",
      "timeStampEnd": "2026-12-16 05:30:00 +0000",
      "crashDiagnostics": [{
        "version": "1.0.0",
        "diagnosticMetaData": {
          "appVersion": "0.1.0", "osVersion": "macOS 26.1 (25B78)",
          "exceptionType": 1, "signal": 11,
          "terminationReason": "Namespace SIGNAL, Code 11 at /Users/someone/Library/x.dylib https://bank.example/login"
        },
        "callStackTree": {
          "callStackPerThread": true,
          "callStacks": [
            {"threadAttributed": false, "callStackRootFrames": [{"binaryName": "libsystem_kernel.dylib", "offsetIntoBinaryTextSegment": 1}]},
            {"threadAttributed": true, "callStackRootFrames": [
              {"binaryName": "Koru", "offsetIntoBinaryTextSegment": 1234, "address": 4295000000,
               "subFrames": [{"binaryName": "/Applications/Koru.app/Contents/Frameworks/Sparkle", "offsetIntoBinaryTextSegment": 99,
                              "subFrames": [{"binaryName": "AppKit", "offsetIntoBinaryTextSegment": 7}]}]}
            ]}
          ]
        }
      }],
      "hangDiagnostics": [{
        "diagnosticMetaData": {"appVersion": "0.1.0", "osVersion": "macOS 26.1", "hangDuration": "2.4 sec"},
        "callStackTree": {"callStacks": [{"threadAttributed": true, "callStackRootFrames": [{"binaryName": "WebKit", "offsetIntoBinaryTextSegment": 5}]}]}
      }]
    }
    """#

    @Test func readsMetricKitPayloads() throws {
        let reports = CrashReport.reports(fromMetricKit: Data(Self.payload.utf8))
        #expect(reports.count == 2)
        let crash = try #require(reports.first)
        #expect(crash.kind == .crash)
        #expect(crash.appVersion == "0.1.0")
        #expect(crash.frames == ["Koru +1234", "Sparkle +99", "AppKit +7"])
        #expect(crash.summary.hasPrefix("1 · 11 · Namespace SIGNAL"))
        #expect(crash.date == Date(timeIntervalSince1970: 1_797_399_000))
        #expect(reports[1].kind == .hang && reports[1].summary == "Hang 2.4 sec" && reports[1].frames == ["WebKit +5"])
    }

    @Test func nothingPersonalSurvives() throws {
        let crash = try #require(CrashReport.reports(fromMetricKit: Data(Self.payload.utf8)).first)
        for leak in ["someone", "bank.example", "/Users", "/Applications"] {
            #expect(!crash.text.contains(leak), "\(leak) must not be in a report")
        }
        #expect(crash.summary.contains("<path>") && crash.summary.contains("<url>"))
        let redacted = CrashReportRedactor.redact("mail me@example.com id 123E4567-E89B-12D3-A456-426614174000")
        #expect(redacted == "mail <email> id <id>")
    }

    @Test func brokenOrEmptyPayloadsGiveNothing() {
        #expect(CrashReport.reports(fromMetricKit: Data("not json".utf8)).isEmpty)
        #expect(CrashReport.reports(fromMetricKit: Data("{}".utf8)).isEmpty)
    }

    @Test func framesStopAtTheLimit() {
        var frame = JSONValue.object(["binaryName": .string("Koru"), "offsetIntoBinaryTextSegment": .number(0)])
        for i in 1...60 {
            frame = .object(["binaryName": .string("Koru"), "offsetIntoBinaryTextSegment": .number(Double(i)), "subFrames": .array([frame])])
        }
        let tree = JSONValue.object(["callStacks": .array([.object(["threadAttributed": .bool(true), "callStackRootFrames": .array([frame])])])])
        #expect(CrashReport.frames(tree).count == CrashReport.maxFrames)
    }

    @Test func issueLinkCarriesTheReportOnly() throws {
        let report = CrashReport(date: Date(timeIntervalSince1970: 0), kind: .crash, appVersion: "25", osVersion: "26.1",
                                 summary: "EXC_BAD_ACCESS", frames: ["Koru +1"])
        let url = try #require(report.issueURL())
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.host == "github.com" && url.path == "/Saissaken/koru/issues/new")
        #expect(items.first { $0.name == "title" }?.value == "Crash in Koru 25: EXC_BAD_ACCESS")
        #expect(items.first { $0.name == "body" }?.value?.contains("Koru +1") == true)
    }

    @Test func logKeepsTheNewestTwenty() {
        var log = CrashReportLog()
        let reports = (0..<25).map {
            CrashReport(date: Date(timeIntervalSince1970: Double($0)), kind: .hang, appVersion: "1", osVersion: "1", summary: "\($0)", frames: [])
        }
        log.add(Array(reports.prefix(10)))
        log.add(Array(reports.suffix(15)))
        #expect(log.reports.count == CrashReportLog.limit)
        #expect(log.reports.first?.summary == "24" && log.reports.last?.summary == "5")
        #expect(log.report(nil)?.summary == "24")
        #expect(log.report("2")?.summary == "23")
        #expect(log.report(String(reports[20].id.uuidString.prefix(8)))?.summary == "20")
        log.clear()
        #expect(log.reports.isEmpty)
    }
}
