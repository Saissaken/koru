import Foundation
import Testing
@testable import BrowserCore

@Suite struct SessionStorageSnapshotTests {
    @Test func parsesStorageOfAWebPage() {
        let snapshot = SessionStorageSnapshot.parse(#"{"origin":"https://outlook.office.com","items":{"msal.token":"abc","n":"1"}}"#)
        #expect(snapshot == SessionStorageSnapshot(origin: "https://outlook.office.com", items: ["msal.token": "abc", "n": "1"]))
    }

    @Test func skipsEmptyOpaqueAndHugeStorage() {
        #expect(SessionStorageSnapshot.parse(#"{"origin":"https://a.com","items":{}}"#) == nil)
        #expect(SessionStorageSnapshot.parse(#"{"origin":"null","items":{"a":"b"}}"#) == nil)
        #expect(SessionStorageSnapshot.parse("not json") == nil)
        let huge = String(repeating: "x", count: SessionStorageSnapshot.maxBytes)
        #expect(SessionStorageSnapshot.parse(#"{"origin":"https://a.com","items":{"a":"\#(huge)"}}"#) == nil)
    }

    @Test func restoreScriptChecksOriginEmptinessAndDeadline() {
        let snapshot = SessionStorageSnapshot(origin: "https://a.com", items: ["k": "v"])
        let script = snapshot.restoreScript(expiresAt: Date(timeIntervalSince1970: 100))
        #expect(script.contains(SessionStorageSnapshot.restoreMarker))
        #expect(script.contains(#"location.origin !== "https:\/\/a.com""#) || script.contains(#"location.origin !== "https://a.com""#))
        #expect(script.contains("Date.now() > 100000"))
        #expect(script.contains("sessionStorage.length > 0"))
        #expect(script.contains(#"{"k":"v"}"#))
    }

    @Test func valuesCantBreakOutOfTheScript() {
        let snapshot = SessionStorageSnapshot(origin: "https://a.com", items: ["k": "\"}); alert(1); ({\"", "</script>": "\u{2028}"])
        let script = snapshot.restoreScript(expiresAt: Date())
        #expect(!script.contains("alert(1); ({\"\n"))
        #expect(script.contains(#"\"}); alert(1); ({\""#))
    }
}
