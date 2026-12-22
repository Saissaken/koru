import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's on-device language model (Foundation Models, macOS 26 and later): whether this Mac can
/// run it right now. Free, private and offline: the model ships with macOS and never sends text away.
///
/// Features that use it create their own `LanguageModelSession`, behind
/// `#if canImport(FoundationModels)` and `#available(macOS 26, *)`, and hide their commands
/// while `isAvailable` is false.
public enum OnDeviceModel {
    public enum Availability: String, Sendable, Codable {
        case available
        /// Intel Macs, and Macs Apple Intelligence doesn't run on.
        case deviceNotEligible
        /// The Mac can run it, but Apple Intelligence is off in System Settings.
        case appleIntelligenceOff
        /// Apple Intelligence is on and the model is still downloading or getting ready.
        case modelNotReady
        /// macOS 15: the framework arrived in macOS 26.
        case needsNewerMacOS
    }

    @MainActor
    public static var availability: Availability {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(.deviceNotEligible):
                return .deviceNotEligible
            case .unavailable(.appleIntelligenceNotEnabled):
                return .appleIntelligenceOff
            case .unavailable(.modelNotReady):
                return .modelNotReady
            case .unavailable:
                return .modelNotReady
            }
        }
        return .needsNewerMacOS
        #else
        return .needsNewerMacOS
        #endif
    }

    @MainActor
    public static var isAvailable: Bool { availability == .available }

    /// Why it can't run, in a sentence for Settings and for agents. Nil when it can.
    @MainActor
    public static var unavailableReason: String? {
        switch availability {
        case .available: nil
        case .deviceNotEligible: String(localized: "This Mac can't run Apple Intelligence.")
        case .appleIntelligenceOff: String(localized: "Turn on Apple Intelligence in System Settings to use it.")
        case .modelNotReady: String(localized: "Apple Intelligence is getting ready. Try again in a few minutes.")
        case .needsNewerMacOS: String(localized: "Needs macOS 26 or later with Apple Intelligence.")
        }
    }
}
