import Foundation
import Testing
@testable import BrowserCore

@Suite struct FingerprintingProtectionTests {
    @Test func usesWebKitsBits() {
        // _WKWebsiteNetworkConnectionIntegrityPolicyEnabled and ...EnhancedTelemetry.
        #expect(FingerprintingProtection.baseline == 1)
        #expect(FingerprintingProtection.fingerprinting == 64)
        #expect(FingerprintingProtection.setter == "_setNetworkConnectionIntegrityPolicy:")
        #expect(FingerprintingProtection.getter == "_networkConnectionIntegrityPolicy")
    }

    @Test func turnsOnAndOffOnlyItsOwnBits() {
        let httpsFirst: UInt = 1 << 1
        let on = FingerprintingProtection.policy(from: httpsFirst, enabled: true)
        #expect(on == httpsFirst | 1 | 64)
        #expect(FingerprintingProtection.isOn(on))
        let off = FingerprintingProtection.policy(from: on, enabled: false)
        #expect(off == httpsFirst)
        #expect(!FingerprintingProtection.isOn(off))
        #expect(FingerprintingProtection.policy(from: 0, enabled: false) == 0)
    }

    @Test func needsBothBitsToCountAsOn() {
        #expect(!FingerprintingProtection.isOn(FingerprintingProtection.baseline))
        #expect(!FingerprintingProtection.isOn(FingerprintingProtection.fingerprinting))
        #expect(FingerprintingProtection.isOn(UInt.max))
    }

    @Test func settingDefaultsOffAndSurvivesOldFiles() throws {
        #expect(!BrowserSettings().protectsFromFingerprinting)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(!old.protectsFromFingerprinting)
        var settings = BrowserSettings()
        settings.protectsFromFingerprinting = true
        let saved = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(saved.protectsFromFingerprinting)
    }

    @Test func commandTakesAnOptionalSwitchAndIsYoursOnly() throws {
        let command = try #require(CommandCatalog.builtIn.first { $0.id == .settingsFingerprintingProtection })
        #expect(command.id.rawValue == "settings.fingerprintingProtection")
        #expect(command.availableToAgents == false)
        #expect(command.arguments.map(\.name) == ["enabled"])
    }
}
