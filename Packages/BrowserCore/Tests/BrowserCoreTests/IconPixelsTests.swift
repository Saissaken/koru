import Foundation
import Testing
@testable import BrowserCore

@Suite struct IconPixelsTests {
    static func pixels(_ width: Int, _ height: Int) -> Data {
        Data((0..<(width * height * 4)).map { UInt8($0 % 251) })
    }

    @Test func acceptsOnlyExactBuffers() throws {
        #expect(IconPixels(width: 2, height: 3, rgba: Self.pixels(2, 3)) != nil)
        #expect(IconPixels(width: 2, height: 3, rgba: Self.pixels(3, 2)) != nil, "same byte count")
        #expect(IconPixels(width: 2, height: 3, rgba: Self.pixels(2, 3).dropLast()) == nil)
        #expect(IconPixels(width: 2, height: 3, rgba: Self.pixels(2, 3) + Data([0])) == nil)
        #expect(IconPixels(width: 0, height: 0, rgba: Data()) == nil)
        #expect(IconPixels(width: -1, height: -4, rgba: Self.pixels(1, 4)) == nil)
        let side = IconPixels.maxSide + 1
        #expect(IconPixels(width: side, height: 1, rgba: Self.pixels(side, 1)) == nil, "the service can't send more than it should")
    }

    @Test func roundTripsThroughTheCache() throws {
        let icon = try #require(IconPixels(width: IconPixels.maxSide, height: 5, rgba: Self.pixels(IconPixels.maxSide, 5)))
        #expect(IconPixels(cacheData: icon.cacheData) == icon)
        let sliced = Data([9, 9]) + icon.cacheData
        #expect(IconPixels(cacheData: sliced.dropFirst(2)) == icon, "works on a slice of a bigger buffer")
    }

    @Test func refusesOtherFiles() throws {
        let icon = try #require(IconPixels(width: 4, height: 4, rgba: Self.pixels(4, 4)))
        #expect(IconPixels(cacheData: icon.cacheData.dropLast()) == nil, "truncated")
        #expect(IconPixels(cacheData: icon.cacheData + Data([1])) == nil, "too long")
        #expect(IconPixels(cacheData: Data()) == nil)
        #expect(IconPixels(cacheData: IconPixels.cacheMagic + Data([4, 4])) == nil)
        // What an older Koru cached: the site's own file, here the start of a PNG and of an ICO.
        #expect(IconPixels(cacheData: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Self.pixels(4, 4)) == nil)
        #expect(IconPixels(cacheData: Data([0, 0, 1, 0, 1, 0]) + Self.pixels(4, 4)) == nil)
        var wrongSize = icon.cacheData
        wrongSize[IconPixels.cacheMagic.count] = 0
        #expect(IconPixels(cacheData: wrongSize) == nil)
    }

    static func fit(_ width: Double, _ height: Double, _ maxSide: Int = IconPixels.maxSide) -> [Int]? {
        IconPixels.fittedSize(width: width, height: height, maxSide: maxSide).map { [$0.width, $0.height] }
    }

    @Test func fitsBigIconsKeepingProportions() throws {
        let side = IconPixels.maxSide
        #expect(Self.fit(16, 16) == [16, 16])
        #expect(Self.fit(512, 512) == [side, side])
        #expect(Self.fit(1024, 256) == [side, side / 4])
        #expect(Self.fit(10_000, 1) == [side, 1], "never rounds a side to zero")
        #expect(Self.fit(512, 512, 1_000) == [side, side], "the caller can't raise the limit")
        #expect(Self.fit(0, 16) == nil)
        #expect(Self.fit(.infinity, 16) == nil)
        #expect(Self.fit(.nan, 16) == nil)
        #expect(Self.fit(16, 16, 0) == nil)
    }
}
