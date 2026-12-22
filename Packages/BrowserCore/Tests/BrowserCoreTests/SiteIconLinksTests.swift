import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteIconLinksTests {
    private let page = URL(string: "https://app.example.com/")!

    private func found(_ html: String) -> [String] { SiteIconLinks.candidates(in: html, page: page).map(\.absoluteString) }

    @Test func theLargestDeclaredIconComesFirst() {
        #expect(found("""
        <!doctype html><html><head>
        <link rel="stylesheet" href="/a.css">
        <link rel="icon" sizes="16x16" href="/small.png">
        <LINK REL='shortcut icon' HREF='/plain.ico'/>
        <link href=/large.png rel=icon sizes=192x192>
        </head></html>
        """) == ["https://app.example.com/large.png", "https://app.example.com/plain.ico", "https://app.example.com/small.png",
                 "https://app.example.com/apple-touch-icon.png"])
    }

    @Test func onlyThePagesHeadCounts() {
        let touch = "https://app.example.com/apple-touch-icon.png"
        #expect(found("<head><!-- <link rel=icon href=/old.png> --><script>var a = '<link rel=icon href=/js.png>'</script></head>") == [touch])
        #expect(found("<head></head><body><link rel=icon href=/body.png></body>") == [touch])
        #expect(found("") == [touch])
        #expect(found("<link rel=icon href=\"/cut") == ["https://app.example.com/cut", touch])
    }

    @Test func addressesResolveAgainstTheBase() {
        #expect(found("<base href='https://cdn.example.com/x/'><link rel=icon href='i.svg?a=1&amp;b=2'>").first == "https://cdn.example.com/x/i.svg?a=1&b=2")
        #expect(found("<link rel=icon href='data:image/png;base64,AAAA'><link rel=icon href='file:///etc/passwd'>").count == 1)
    }

    @Test func iconsForDarkPagesAndMasksComeLastOrNever() {
        let html = "<link rel=icon media='(prefers-color-scheme: dark)' sizes=64x64 href=/dark.png><link rel=icon href=/light.png><link rel=mask-icon href=/mask.svg><link rel=icon sizes=1024x1024 href=/huge.png>"
        #expect(found(html) == ["https://app.example.com/light.png", "https://app.example.com/dark.png", "https://app.example.com/apple-touch-icon.png"])
    }
}

@Suite struct IconToneTests {
    /// A 10×10 icon whose first `painted` pixels have `color` (premultiplied RGBA), the rest clear.
    private func icon(_ color: [UInt8], painted: Int) throws -> IconPixels {
        let bytes = (0..<100).flatMap { $0 < painted ? color : [0, 0, 0, 0] }
        return try #require(IconPixels(width: 10, height: 10, rgba: Data(bytes)))
    }

    @Test func aDarkOrLightShapeAloneHasATone() throws {
        #expect(try icon([20, 20, 24, 255], painted: 60).tone == .dark)
        #expect(try icon([250, 250, 250, 255], painted: 60).tone == .light)
        // Half see-through white is still white.
        #expect(try icon([125, 125, 125, 127], painted: 60).tone == .light)
    }

    @Test func colorsAndFullBackgroundsHaveNone() throws {
        #expect(try icon([217, 119, 87, 255], painted: 60).tone == nil)
        #expect(try icon([0, 0, 0, 255], painted: 96).tone == nil)
        #expect(try icon([0, 0, 0, 0], painted: 0).tone == nil)
    }
}
