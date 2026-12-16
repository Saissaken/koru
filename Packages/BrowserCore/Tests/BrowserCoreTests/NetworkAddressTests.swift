import Foundation
import Testing
@testable import BrowserCore

@Suite struct NetworkAddressTests {
    @Test func publicAddressesAndNames() {
        for host in ["example.com", "www.apple.com.", "8.8.8.8", "1.1.1.1", "[2606:4700:4700::1111]", "2001:4860:4860::8888", "172.32.0.1", "100.128.0.1", "::ffff:8.8.8.8"] {
            #expect(NetworkAddress.isPublic(host), "\(host)")
        }
    }

    @Test func loopbackAndPrivateIPv4AreRefused() {
        let hosts = ["127.0.0.1", "127.1", "127.255.255.254", "10.0.0.1", "172.16.0.1", "172.31.255.255", "192.168.1.1",
                     "100.64.0.1", "100.127.255.255", "169.254.169.254", "0.0.0.0", "0", "255.255.255.255", "224.0.0.251",
                     "198.18.0.1", "192.0.2.1"]
        for host in hosts { #expect(!NetworkAddress.isPublic(host), "\(host)") }
    }

    @Test func otherSpellingsOfLoopbackAreRefused() {
        // Decimal, hex, octal, mixed and short forms that inet_aton and URL parsers accept.
        let hosts = ["2130706433", "0x7f000001", "0x7f.1", "0x7F.0.0.1", "0177.0.0.1", "0177.1", "017700000001", "127.0.1",
                     "3232235777", "0xc0.0xa8.1.1", "0300.0250.0.1", "167772161", "127.0.0.1.", "0x", "0xa9fea9fe"]
        for host in hosts { #expect(!NetworkAddress.isPublic(host), "\(host)") }
        #expect(NetworkAddress.canonical("0x7f.1") == "127.0.0.1")
        #expect(NetworkAddress.canonical("2130706433") == "127.0.0.1")
        #expect(NetworkAddress.canonical("0177.0.0.1") == "127.0.0.1")
    }

    @Test func unparsableNumericHostsAreRefused() {
        for host in ["127.0.0.1.5", "99999999999", "1.2.3.256", "0x1g", "08.0.0.1"] {
            #expect(!NetworkAddress.isPublic(host), "\(host)")
        }
    }

    @Test func localIPv6IsRefused() {
        let hosts = ["::1", "[::1]", "::", "0:0:0:0:0:0:0:1", "fe80::1", "[fe80::1%en0]", "fe80::1%25en0", "fc00::1", "fd12:3456::1",
                     "fec0::1", "ff02::fb", "::ffff:127.0.0.1", "[::ffff:7f00:1]", "::ffff:192.168.0.1", "::127.0.0.1",
                     "::ffff:169.254.169.254", "64:ff9b::10.0.0.1", "64:ff9b:1::1", "2002:7f00:1::", "2001:db8::1", "2001::1", "1:2:3"]
        for host in hosts { #expect(!NetworkAddress.isPublic(host), "\(host)") }
    }

    @Test func localNamesAreRefused() {
        for host in ["localhost", "LOCALHOST.", "app.localhost", "printer.local", "router", "nas.home.arpa", "db.internal", "box.lan", "", nil] {
            #expect(!NetworkAddress.isPublic(host), "\(String(describing: host))")
        }
    }

    func allows(_ icon: String, page: String?) -> Bool {
        guard let iconURL = URL(string: icon) else { return false }
        return FaviconFetchPolicy.allows(iconURL, forPage: page.flatMap(URL.init(string:)))
    }

    @Test func publicPagesCannotPointIconsAtLocalServers() {
        #expect(allows("https://example.com/favicon.ico", page: "https://example.com/"))
        #expect(allows("https://cdn.example.net/icon.png", page: "https://example.com/"))
        #expect(!allows("http://127.0.0.1:631/admin", page: "https://evil.example/"))
        #expect(!allows("http://2130706433/", page: "https://evil.example/"))
        #expect(!allows("http://0x7f.1:8080/", page: "https://evil.example/"))
        #expect(!allows("http://[::ffff:127.0.0.1]/", page: "https://evil.example/"))
        #expect(!allows("http://192.168.1.1/cgi-bin/reboot", page: "https://evil.example/"))
        #expect(!allows("http://169.254.169.254/latest/meta-data/", page: "https://evil.example/"))
        #expect(!allows("http://printer.local/", page: "https://evil.example/"))
        #expect(!allows("http://localhost:3000/", page: nil))
        #expect(!allows("http://user@localhost/", page: "https://evil.example/"))
    }

    @Test func aLocalPageMayShowItsOwnIcon() {
        #expect(allows("http://192.168.1.1/favicon.ico", page: "http://192.168.1.1/status"))
        #expect(allows("http://localhost:3000/icon.png", page: "http://localhost:3000/"))
        #expect(allows("http://127.0.0.1/favicon.ico", page: "http://0x7f.1/"))
        #expect(allows("http://printer.local/icon.png", page: "http://printer.local:80/"))
        // But not another server, port or scheme on the local network.
        #expect(!allows("http://192.168.1.2/favicon.ico", page: "http://192.168.1.1/"))
        #expect(!allows("http://localhost:631/", page: "http://localhost:3000/"))
        #expect(!allows("https://192.168.1.1/favicon.ico", page: "http://192.168.1.1/"))
    }

    @Test func onlyWebSchemes() {
        #expect(!allows("file:///etc/passwd", page: "https://example.com/"))
        #expect(!allows("ftp://example.com/icon.ico", page: "https://example.com/"))
        #expect(!allows("data:image/png;base64,AAAA", page: "https://example.com/"))
    }
}
