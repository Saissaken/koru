import Foundation
import Testing
@testable import BrowserCore

@Suite struct ProfileProxyTests {
    @Test func parsesWhatPeopleType() throws {
        let socks = try ProfileProxy.parse(kind: "SOCKS", host: " Proxy.Example.com ", port: 1080, username: " alice ")
        #expect(socks == ProfileProxy(kind: .socks5, host: "proxy.example.com", port: 1080, username: "alice"))
        #expect(socks.summary == "SOCKS5 alice@proxy.example.com:1080")
        let http = try ProfileProxy.parse(kind: "connect", host: "10.0.0.2", port: 3128, username: "  ")
        #expect(http == ProfileProxy(kind: .http, host: "10.0.0.2", port: 3128))
        #expect(http.summary == "HTTP 10.0.0.2:3128")
    }

    @Test func takesIPv6WithOrWithoutBrackets() throws {
        let bare = try ProfileProxy.parse(kind: "http", host: "::1", port: 8080)
        let bracketed = try ProfileProxy.parse(kind: "http", host: "[FE80::1]", port: 8080)
        #expect(bare.host == "::1")
        #expect(bracketed.host == "fe80::1")
        #expect(bracketed.summary == "HTTP [fe80::1]:8080")
    }

    @Test func refusesWhatIsNoProxy() {
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "ftp", host: "proxy.example.com", port: 21) }
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "http", host: "", port: 8080) }
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "http", host: "http://proxy.example.com", port: 8080) }
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "http", host: "proxy.example.com:8080", port: 8080) }
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "http", host: "-bad.example.com", port: 8080) }
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "http", host: "proxy..example.com", port: 8080) }
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "http", host: "proxy.example.com", port: 0) }
        #expect(throws: CommandError.self) { try ProfileProxy.parse(kind: "http", host: "proxy.example.com", port: 70000) }
    }

    @Test func profilesKeepTheirProxyAndOldOnesHaveNone() throws {
        var profile = Profile(name: "Work")
        profile.proxy = ProfileProxy(kind: .socks5, host: "proxy.example.com", port: 1080)
        let decoded = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
        #expect(decoded.proxy == profile.proxy)

        let old = Data(#"{"id":"\#(UUID().uuidString)","name":"Home","symbol":"house"}"#.utf8)
        #expect(try JSONDecoder().decode(Profile.self, from: old).proxy == nil)
        let newer = Data(#"{"id":"\#(UUID().uuidString)","name":"Home","symbol":"house","proxy":{"kind":"quic"}}"#.utf8)
        #expect(try JSONDecoder().decode(Profile.self, from: newer).proxy == nil)
    }
}
