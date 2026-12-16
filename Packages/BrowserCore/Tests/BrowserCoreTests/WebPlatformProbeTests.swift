import Foundation
import Testing
@testable import BrowserCore

@Suite struct WebPlatformProbeTests {
    @Test func everyFeatureHasItsOwnTryBlock() {
        let script = WebPlatformProbe.script
        #expect(script.hasPrefix("const result = {};"))
        #expect(script.hasSuffix("return JSON.stringify(result);"))
        for feature in WebPlatformProbe.features {
            #expect(script.contains("result['\(feature.id)'] = !!(\(feature.test));"))
        }
    }

    @Test func idsAreUnique() {
        let ids = WebPlatformProbe.features.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func parsesTheAnswer() {
        #expect(WebPlatformProbe.parse(#"{"webGPU":true,"opfs":false}"#) == ["webGPU": true, "opfs": false])
        #expect(WebPlatformProbe.parse("not json") == nil)
        #expect(WebPlatformProbe.parse(#"["webGPU"]"#) == nil)
    }

    @Test func missingCountsOnlyRequiredFeaturesForThisSafari() {
        var answer = Dictionary(uniqueKeysWithValues: WebPlatformProbe.features.map { ($0.id, true) })
        #expect(WebPlatformProbe.missing(in: answer, safariMajor: 26).isEmpty)

        answer["webGPU"] = false
        answer["pushManager"] = false
        #expect(WebPlatformProbe.missing(in: answer, safariMajor: 26).isEmpty, "report-only features never fail")

        answer["audioEncoder"] = false
        #expect(WebPlatformProbe.missing(in: answer, safariMajor: 18).isEmpty, "AudioEncoder is only required from Safari 26")
        #expect(WebPlatformProbe.missing(in: answer, safariMajor: 26).map(\.id) == ["audioEncoder"])

        answer.removeValue(forKey: "serviceWorker")
        #expect(WebPlatformProbe.missing(in: answer, safariMajor: 26).map(\.id) == ["serviceWorker", "audioEncoder"])
    }

    @Test func safariMajor() {
        #expect(WebPlatformProbe.major(of: "26.2") == 26)
        #expect(WebPlatformProbe.major(of: "18.4.1") == 18)
        #expect(WebPlatformProbe.major(of: "") == 0)
    }
}

@Suite struct SignInUserAgentTests {
    func url(_ text: String) -> URL { URL(string: text)! }

    @Test func signInPagesStaySafariWhenPresentingAsChromeEverywhere() {
        let rules = UserAgentRules(defaultIdentity: .chrome)
        #expect(rules.identity(for: url("https://accounts.google.com/v3/signin")) == .safari)
        #expect(rules.identity(for: url("https://login.microsoftonline.com/common/oauth2")) == .safari)
        #expect(rules.identity(for: url("https://challenges.cloudflare.com/turnstile")) == .safari)
        #expect(rules.identity(for: url("https://mail.google.com/")) == .chrome)
    }

    @Test func aParentDomainRuleDoesNotReachSignIn() {
        let rules = UserAgentRules(sites: ["google.com": .chrome])
        #expect(rules.identity(for: url("https://docs.google.com/")) == .chrome)
        #expect(rules.identity(for: url("https://accounts.google.com/")) == .safari)
    }

    @Test func aRuleForTheExactHostWins() {
        let rules = UserAgentRules(defaultIdentity: .chrome, sites: ["accounts.google.com": .firefox])
        #expect(rules.identity(for: url("https://accounts.google.com/")) == .firefox)
    }

    @Test func signInHostsMatchSubdomainsOnly() {
        #expect(UserAgentRules.isSignIn("accounts.google.com"))
        #expect(UserAgentRules.isSignIn("eu.login.microsoftonline.com"))
        #expect(!UserAgentRules.isSignIn("google.com"))
        #expect(!UserAgentRules.isSignIn("notaccounts.google.com"))
    }
}
