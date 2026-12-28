import Foundation
import Testing
@testable import BrowserCore

/// Koru's default keys on Spanish, Latin American, German and French Mac layouts.
@Suite struct KeyPressTests {
    let shortcuts = Shortcuts()

    func command(_ press: KeyPress) -> CommandID? { shortcuts.invocation(for: press)?.id }

    @Test func usLayoutIsUnchanged() {
        #expect(command(KeyPress(modifiers: [.command], base: "[")) == .pageBack)
        #expect(command(KeyPress(modifiers: [.command, .shift], base: "n", typed: "N")) == .privateOpen)
        #expect(command(KeyPress(modifiers: [.command, .shift], base: "]", typed: "}")) == .tabsNext)
        #expect(command(KeyPress(modifiers: [.command, .shift], base: "2", typed: "@", numberRowDigit: 2)) == .screenshotCapture)
    }

    @Test func spanishBracketsAndBackslashNeedOption() {
        // Spanish ISO: ⌥` types "[", ⌥+ types "]", ⌥º types "\".
        #expect(command(KeyPress(modifiers: [.command, .option], base: "`", typed: "[")) == .pageBack)
        #expect(command(KeyPress(modifiers: [.command, .option], base: "+", typed: "]")) == .pageForward)
        #expect(command(KeyPress(modifiers: [.command, .option], base: "º", typed: "\\")) == .splitOpen)
        #expect(command(KeyPress(modifiers: [.command, .control, .option], base: "º", typed: "\\")) == .splitFocusOther)
    }

    @Test func spanishZoomAndSpelling() {
        // "=" is ⇧0 and ";" is ⇧, on Spanish and German.
        #expect(command(KeyPress(modifiers: [.command, .shift], base: "0", typed: "=", numberRowDigit: 0)) == .pageZoomIn)
        #expect(command(KeyPress(modifiers: [.command], base: "+")) == .pageZoomIn)
        #expect(command(KeyPress(modifiers: [.command], base: "-")) == .pageZoomOut)
        #expect(command(KeyPress(modifiers: [.command, .shift], base: ",", typed: ";")) == .spellingCheckNow)
        #expect(command(KeyPress(modifiers: [.command], base: ",")) == .settingsOpen)
    }

    @Test func germanBracketsOnTheNumberRow() {
        // German: ⌥5 "[", ⌥6 "]". The literal ⌥⌘5 isn't bound, so it reads as ⌘[.
        #expect(command(KeyPress(modifiers: [.command, .option], base: "5", typed: "[", numberRowDigit: 5)) == .pageBack)
        #expect(command(KeyPress(modifiers: [.command, .option], base: "6", typed: "]", numberRowDigit: 6)) == .pageForward)
        #expect(command(KeyPress(modifiers: [.command], base: "y")) == .libraryShow)
    }

    @Test func frenchNumberRow() {
        // AZERTY types &é"'( on the number row without ⇧.
        #expect(command(KeyPress(modifiers: [.command], base: "&", numberRowDigit: 1)) == .tabsSelectPosition)
        let second = shortcuts.invocation(for: KeyPress(modifiers: [.command], base: "é", numberRowDigit: 2))
        #expect(second?.arguments["position"] == .integer(2))
        #expect(command(KeyPress(modifiers: [.command, .control], base: "à", numberRowDigit: 0)) == .mediaResetSpeed)
        #expect(command(KeyPress(modifiers: [.command, .shift], base: "é", typed: "2", numberRowDigit: 2)) == .screenshotCapture)
        // ";" types "." with ⇧ on AZERTY.
        #expect(command(KeyPress(modifiers: [.command, .control, .shift], base: ";", typed: ".")) == .mediaSpeedUp)
    }

    @Test func literalChordWinsOverReadings() {
        // ⌥⌘V is bound itself; it isn't read as the character ⌥V types.
        #expect(command(KeyPress(modifiers: [.command, .option], base: "v", typed: "◊")) == .tabsPasteAndGo)
        #expect(KeyPress(modifiers: [.command], base: "[").chords.count == 1)
    }
}
