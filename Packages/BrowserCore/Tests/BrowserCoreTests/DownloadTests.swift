import Foundation
import Testing
@testable import BrowserCore

@Suite struct DownloadListTests {
    @Test func newestFirstAndProgress() throws {
        var list = DownloadList()
        let a = Download(fileName: "a.zip")
        let b = Download(fileName: "b.zip")
        list.add(a)
        list.add(b)
        #expect(list.items.map(\.fileName) == ["b.zip", "a.zip"])

        list.progress(a.id, received: 50, total: 200)
        let item = try #require(list.item(a.id))
        #expect(item.fraction == 0.25)
        #expect(item.statusText == "25%")
        #expect(list.active.count == 2)
    }

    @Test func unknownSizeShowsBytes() {
        var list = DownloadList()
        let a = Download(fileName: "stream.bin")
        list.add(a)
        list.progress(a.id, received: 3_200_000, total: nil)
        #expect(list.item(a.id)?.fraction == nil)
        #expect(list.item(a.id)?.statusText == "3.2 MB")
    }

    @Test func endsOnceAndClears() {
        var list = DownloadList()
        let done = Download(fileName: "done.pdf")
        let stopped = Download(fileName: "stopped.pdf")
        let running = Download(fileName: "running.pdf")
        for item in [done, stopped, running] { list.add(item) }
        list.progress(done.id, received: 10, total: nil)
        list.finish(done.id)
        list.cancel(stopped.id)
        // A late failure doesn't turn a cancelled download into a failed one.
        list.fail(stopped.id, reason: "Network")
        #expect(list.item(done.id)?.state == .finished)
        #expect(list.item(done.id)?.fraction == 1)
        #expect(list.item(done.id)?.totalBytes == 10)
        #expect(list.item(stopped.id)?.state == .cancelled)
        // Progress after the end is ignored.
        list.progress(stopped.id, received: 99, total: 100)
        #expect(list.item(stopped.id)?.receivedBytes == 0)

        list.clearEnded()
        #expect(list.items.map(\.id) == [running.id])
    }

    @Test func undoClearPutsDownloadsBackInPlace() {
        var list = DownloadList()
        let old = Download(fileName: "old.pdf")
        let running = Download(fileName: "running.pdf")
        let recent = Download(fileName: "recent.pdf")
        for item in [old, running, recent] { list.add(item) }
        list.finish(old.id)
        list.finish(recent.id)
        #expect(list.items.map(\.fileName) == ["recent.pdf", "running.pdf", "old.pdf"])

        let cleared = list.clearEnded()
        #expect(cleared.entries.map(\.item.fileName) == ["recent.pdf", "old.pdf"])
        #expect(list.items.map(\.fileName) == ["running.pdf"])

        // A download that started after clearing stays on top.
        list.add(Download(fileName: "new.zip"))
        list.restore(cleared)
        #expect(list.items.map(\.fileName) == ["new.zip", "recent.pdf", "running.pdf", "old.pdf"])

        // Undoing twice adds nothing.
        list.restore(cleared)
        #expect(list.items.count == 4)
    }

    @Test func clearingNothingHasNothingToUndo() {
        var list = DownloadList()
        list.add(Download(fileName: "running.pdf"))
        #expect(list.clearEnded().isEmpty)
    }

    @Test func relaunchMarksRunningAsInterrupted() {
        var list = DownloadList()
        let running = Download(fileName: "big.dmg")
        list.add(running)
        let after = list.afterRelaunch()
        #expect(after.item(running.id)?.state == .failed)
        #expect(after.item(running.id)?.statusText == "Interrupted")
    }

    @Test func keepsAtMostFiftyAndNeverDropsRunning() {
        var list = DownloadList()
        let running = Download(fileName: "running")
        list.add(running)
        for index in 0..<60 {
            let item = Download(fileName: "\(index)")
            list.add(item)
            list.finish(item.id)
        }
        #expect(list.items.count == DownloadList.maxItems)
        #expect(list.item(running.id) != nil)
        #expect(list.items.first?.fileName == "59")
    }

    @Test func survivesJSON() throws {
        var list = DownloadList()
        var item = Download(fileName: "a.txt", sourceURL: URL(string: "https://example.com/a.txt"))
        item.fileURL = URL(fileURLWithPath: "/tmp/a.txt")
        list.add(item)
        let data = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(DownloadList.self, from: data) == list)
    }

    @Test func byteCounts() {
        #expect(Download.byteCount(0) == "0 bytes")
        #expect(Download.byteCount(999) == "999 bytes")
        #expect(Download.byteCount(1_000) == "1 KB")
        #expect(Download.byteCount(15_400_000) == "15 MB")
        #expect(Download.byteCount(2_500_000_000) == "2.5 GB")
    }
}

@Suite struct DownloadNamingTests {
    @Test func sanitizesNames() {
        #expect(DownloadNaming.sanitized("report.pdf") == "report.pdf")
        #expect(DownloadNaming.sanitized("../../etc/passwd") == "-..-etc-passwd")
        #expect(DownloadNaming.sanitized(".hidden") == "hidden")
        #expect(DownloadNaming.sanitized("a:b\u{0}c") == "a-b-c")
        #expect(DownloadNaming.sanitized("   ") == "Download")
        // A cut that ends on dots or a space is tidied too, so sanitizing twice changes nothing.
        let cut = DownloadNaming.sanitized("report" + String(repeating: ".", count: 300) + String(repeating: "x", count: 40))
        #expect(cut == "report" && DownloadNaming.sanitized(cut) == cut)
        #expect(DownloadNaming.sanitized("") == "Download")
        let long = DownloadNaming.sanitized(String(repeating: "x", count: 300) + ".zip")
        #expect(long.count == 200 && long.hasSuffix(".zip"))
    }

    @Test func uniqueNamesLikeFinder() {
        let taken: Set<String> = ["report.pdf", "report 2.pdf", "notes", "backup.tar.gz"]
        #expect(DownloadNaming.unique("new.pdf") { taken.contains($0) } == "new.pdf")
        #expect(DownloadNaming.unique("report.pdf") { taken.contains($0) } == "report 3.pdf")
        #expect(DownloadNaming.unique("notes") { taken.contains($0) } == "notes 2")
        #expect(DownloadNaming.unique("backup.tar.gz") { taken.contains($0) } == "backup 2.tar.gz")
    }
}

@Suite struct DownloadResumeTests {
    @Test func onlyEndedDownloadsThatDidNotFinishResume() {
        var list = DownloadList()
        let done = Download(fileName: "done.pdf")
        let failed = Download(fileName: "failed.zip")
        let stopped = Download(fileName: "stopped.zip")
        let running = Download(fileName: "running.zip")
        for item in [done, failed, stopped, running] { list.add(item) }
        list.finish(done.id)
        list.fail(failed.id, reason: "Network")
        list.cancel(stopped.id)
        #expect(list.item(done.id)?.canResume == false)
        #expect(list.item(failed.id)?.canResume == true)
        #expect(list.item(stopped.id)?.canResume == true)
        #expect(list.item(running.id)?.canResume == false)

        // Restarting a finished one changes nothing.
        list.restart(done.id, keepingBytes: false)
        #expect(list.item(done.id)?.state == .finished)
    }

    @Test func resumeKeepsBytesRestartStartsOver() {
        var list = DownloadList()
        let a = Download(fileName: "a.zip")
        let b = Download(fileName: "b.zip")
        list.add(a)
        list.add(b)
        list.progress(a.id, received: 40, total: 100)
        list.progress(b.id, received: 40, total: 100)
        list.fail(a.id, reason: "Network")
        list.cancel(b.id)

        list.restart(a.id, keepingBytes: true)
        let resumed = list.item(a.id)
        #expect(resumed?.state == .downloading)
        #expect(resumed?.error == nil && resumed?.finishedAt == nil)
        #expect(resumed?.receivedBytes == 40 && resumed?.totalBytes == 100)

        list.restart(b.id, keepingBytes: false)
        let restarted = list.item(b.id)
        #expect(restarted?.state == .downloading)
        #expect(restarted?.receivedBytes == 0 && restarted?.totalBytes == nil)
        #expect(list.active.count == 2)
    }
}

@Suite struct DownloadLocationTests {
    @Test func folderPaths() {
        let home = "/Users/someone"
        #expect(DownloadLocation.folderPath(from: "~", home: home) == home)
        #expect(DownloadLocation.folderPath(from: " ~/Desktop/ ", home: home) == "/Users/someone/Desktop")
        #expect(DownloadLocation.folderPath(from: "/Volumes/Disk/a/../Files", home: home) == "/Volumes/Disk/Files")
        #expect(DownloadLocation.folderPath(from: "file:///Users/someone/My%20Files", home: home) == "/Users/someone/My Files")
        #expect(DownloadLocation.folderPath(from: "Desktop", home: home) == nil)
        #expect(DownloadLocation.folderPath(from: "", home: home) == nil)
        #expect(DownloadLocation.folderPath(from: "https://example.com/", home: home) == nil)
    }

    @Test func settingsKeepTheFolderAndTheQuestion() throws {
        var settings = BrowserSettings()
        #expect(settings.downloadLocation == nil)
        #expect(!settings.asksWhereToSave)
        settings.downloadLocation = DownloadLocation(path: "/Users/someone/Desktop", bookmark: Data([1, 2, 3]))
        settings.asksWhereToSave = true
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.downloadLocation == settings.downloadLocation)
        #expect(decoded.downloadLocation?.name == "Desktop")
        #expect(decoded.asksWhereToSave)

        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"confirmsQuit":false}"#.utf8))
        #expect(old.downloadLocation == nil && !old.asksWhereToSave)
    }
}
