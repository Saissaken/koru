import Foundation
import Testing
@testable import BrowserCore

@Suite struct PDFExportTests {
    let downloads = URL(fileURLWithPath: "/Users/me/Downloads", isDirectory: true)

    @Test func fileNamesComeFromTheTitle() {
        #expect(PDFExport.fileName(forTitle: "Example Domain") == "Example Domain.pdf")
        #expect(PDFExport.fileName(forTitle: "a/b: c?\n d") == "a b c d.pdf")
        #expect(PDFExport.fileName(forTitle: "  ") == "Page.pdf")
        #expect(PDFExport.fileName(forTitle: ".hidden") == "hidden.pdf")
    }

    @Test func defaultGoesToDownloadsWithoutReplacingFiles() throws {
        let first = try PDFExport.destination(path: nil, title: "Example", downloads: downloads, onlyInDownloads: true) { _ in false }
        #expect(first.path == "/Users/me/Downloads/Example.pdf")
        let taken: Set<String> = ["/Users/me/Downloads/Example.pdf", "/Users/me/Downloads/Example 2.pdf"]
        let next = try PDFExport.destination(path: "", title: "Example", downloads: downloads, onlyInDownloads: true) { taken.contains($0.path) }
        #expect(next.path == "/Users/me/Downloads/Example 3.pdf")
    }

    @Test func relativePathsAreInDownloadsAndGetPDFExtension() throws {
        let url = try PDFExport.destination(path: "reports/today", title: "", downloads: downloads, onlyInDownloads: true) { _ in false }
        #expect(url.path == "/Users/me/Downloads/reports/today.pdf")
        let kept = try PDFExport.destination(path: "/Users/me/Downloads/a.PDF", title: "", downloads: downloads, onlyInDownloads: true) { _ in false }
        #expect(kept.lastPathComponent == "a.PDF")
    }

    @Test func agentsStayInDownloads() throws {
        for path in ["/etc/hosts.pdf", "../Desktop/x.pdf", "/Users/me/DownloadsEvil/x.pdf", "/Users/me/Downloads/../x.pdf"] {
            #expect(throws: CommandError.self) {
                try PDFExport.destination(path: path, title: "", downloads: downloads, onlyInDownloads: true) { _ in false }
            }
        }
        // People choose any place.
        let anywhere = try PDFExport.destination(path: "/tmp/page.pdf", title: "", downloads: downloads, onlyInDownloads: false) { _ in false }
        #expect(anywhere.path.hasSuffix("/tmp/page.pdf"))
    }

    @Test func recognizesPDFData() {
        #expect(PDFExport.isPDF(Data("%PDF-1.4\n".utf8)))
        #expect(!PDFExport.isPDF(Data("<html>".utf8)))
    }

    @Test func commandsAreDeclared() throws {
        let catalog = CommandCatalog()
        let find = try #require(catalog.descriptor(.pageFindText))
        #expect(find.availableToAgents && find.arguments.contains { $0.name == "text" && !$0.isRequired })
        #expect(try #require(catalog.descriptor(.pageSavePDF)).availableToAgents)
        for id in [CommandID.pagePrint, .pageFindNext, .pageFindPrevious] {
            #expect(try #require(catalog.descriptor(id)).availableToAgents == false)
        }
    }
}
