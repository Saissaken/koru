import Foundation
import Testing
@testable import BrowserCore

@Suite struct VideoSpeedTests {
    @Test func stepsUpAndDown() {
        #expect(VideoSpeed.rate(after: .faster, from: 1) == 1.25)
        #expect(VideoSpeed.rate(after: .slower, from: 1) == 0.75)
        #expect(VideoSpeed.rate(after: .faster, from: 2) == 2.5)
        #expect(VideoSpeed.rate(after: .reset, from: 2.5) == 1)
    }

    @Test func aSpeedBetweenStepsGoesToTheNextOne() {
        #expect(VideoSpeed.rate(after: .faster, from: 1.1) == 1.25)
        #expect(VideoSpeed.rate(after: .slower, from: 1.1) == 1)
    }

    @Test func stopsAtTheEnds() {
        #expect(VideoSpeed.rate(after: .faster, from: 3) == 3)
        #expect(VideoSpeed.rate(after: .faster, from: 16) == 3)
        #expect(VideoSpeed.rate(after: .slower, from: 0.25) == 0.25)
    }

    @Test func labels() {
        #expect(VideoSpeed.label(1) == "1×")
        #expect(VideoSpeed.label(1.5) == "1.5×")
        #expect(VideoSpeed.label(0.25) == "0.25×")
        #expect(VideoSpeed.label(2) == "2×")
    }
}
