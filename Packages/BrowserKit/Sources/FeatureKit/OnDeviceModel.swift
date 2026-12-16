import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's on-device language model (Apple Intelligence), shared by the features that use it.
/// It's free, private and needs no download from Koru; it exists on Apple silicon Macs with
/// macOS 26 or later and Apple Intelligence turned on. Without it, those features don't appear.
public enum OnDeviceModel {
    public enum Availability: Equatable, Sendable {
        case available
        /// This Mac can't run Apple Intelligence (an Intel Mac, for example).
        case deviceNotEligible
        /// Apple Intelligence is off in System Settings.
        case appleIntelligenceOff
        /// The model is still downloading, or the system is busy.
        case modelNotReady
        /// macOS 15: the model arrived with macOS 26.
        case needsNewerMacOS
    }

    @MainActor public static var availability: Availability {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return .available
            case .unavailable(.deviceNotEligible): return .deviceNotEligible
            case .unavailable(.appleIntelligenceNotEnabled): return .appleIntelligenceOff
            case .unavailable: return .modelNotReady
            }
        }
        #endif
        return .needsNewerMacOS
    }

    @MainActor public static var isAvailable: Bool { availability == .available }

    /// Why the model can't be used, for Settings. Nil when it can.
    @MainActor public static var unavailableReason: String? {
        switch availability {
        case .available: nil
        case .deviceNotEligible: String(localized: "Needs a Mac with Apple silicon that supports Apple Intelligence.")
        case .appleIntelligenceOff: String(localized: "Turn on Apple Intelligence in System Settings to use this.")
        case .modelNotReady: String(localized: "Apple Intelligence is getting ready. Try again in a few minutes.")
        case .needsNewerMacOS: String(localized: "Needs macOS 26 or later.")
        }
    }
}
