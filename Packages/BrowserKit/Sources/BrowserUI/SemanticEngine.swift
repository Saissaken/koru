import BrowserCore
import CoreGraphics
import Foundation
import IOKit.ps
import NaturalLanguage

// The Mac's side of search by meaning: Apple's on-device language models turn text into
// vectors (BrowserCore's `SemanticIndex` stores and searches them). Nothing leaves the Mac.

/// Apple's contextual model for Latin-script languages, its token vectors averaged into one.
/// One model reads English, Spanish, French, German and more, so a search in one language can
/// find a page in another.
final class ContextualEmbedder: SemanticEmbedder, @unchecked Sendable {
    // Not thread-safe: only `SemanticEngine` calls it, one call at a time.
    private let model: NLContextualEmbedding
    let modelID: String
    let dimension: Int

    /// Nil when the model's files aren't on this Mac yet, or it doesn't load.
    init?() {
        guard let model = NLContextualEmbedding(script: .latin), model.hasAvailableAssets else { return nil }
        do { try model.load() } catch { return nil }
        self.model = model
        modelID = "contextual.\(model.modelIdentifier).r\(model.revision)"
        dimension = model.dimension
    }

    deinit { model.unload() }

    /// Asks macOS for the model's files once, quietly. True when they're on the Mac.
    static func requestAssets() async -> Bool {
        guard let model = NLContextualEmbedding(script: .latin) else { return false }
        if model.hasAvailableAssets { return true }
        return (try? await model.requestAssets()) == .available
    }

    func embed(_ text: String) -> [Float]? {
        guard !text.isEmpty, let result = try? model.embeddingResult(for: text, language: nil) else { return nil }
        var sum = [Double](repeating: 0, count: dimension)
        var tokens = 0
        result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { vector, _ in
            for i in 0..<min(vector.count, sum.count) { sum[i] += vector[i] }
            tokens += 1
            return true
        }
        guard tokens > 0 else { return nil }
        return sum.map { Float($0 / Double(tokens)) }
    }
}

/// Apple's sentence model for one language. Older and per language, but always on the Mac.
final class SentenceEmbedder: SemanticEmbedder, @unchecked Sendable {
    // Not thread-safe: only `SemanticEngine` calls it, one call at a time.
    private let model: NLEmbedding
    let modelID: String
    let dimension: Int

    init?(language: NLLanguage) {
        guard let model = NLEmbedding.sentenceEmbedding(for: language) else { return nil }
        self.model = model
        modelID = "sentence.\(language.rawValue).r\(model.revision)"
        dimension = model.dimension
    }

    /// The person's first language, if Apple has a sentence model for it, else English.
    static func preferred() -> SentenceEmbedder? {
        let code = Locale.preferredLanguages.first.map { Locale(identifier: $0).language.languageCode?.identifier ?? "en" } ?? "en"
        return SentenceEmbedder(language: NLLanguage(rawValue: code)) ?? SentenceEmbedder(language: .english)
    }

    func embed(_ text: String) -> [Float]? {
        guard !text.isEmpty else { return nil }
        return model.vector(for: text)?.map(Float.init)
    }
}

/// Owns the one model every profile shares. It's loaded the first time it's needed (⌘T opens, or
/// the indexer has work) and let go after a few idle minutes, so it costs no memory otherwise.
actor SemanticEngine {
    static let shared = SemanticEngine()
    /// How long the model stays loaded after its last use.
    static let keepLoaded: Duration = .seconds(180)

    private var embedder: (any SemanticEmbedder)?
    private var setup: Task<(any SemanticEmbedder)?, Never>?
    private var unload: Task<Void, Never>?
    private var askedForAssets = false

    /// The model's id, once it has been loaded at least once.
    private(set) var modelID: String?

    /// Loads the model ahead of the first query, so the first related pages arrive fast.
    func prewarm() async { _ = await current() }

    /// The text's vector and the model that made it. Nil if no model is available.
    func embed(_ text: String) async -> (modelID: String, vector: [Float])? {
        guard let embedder = await current(), let vector = embedder.embed(text) else { return nil }
        scheduleUnload()
        return (embedder.modelID, vector)
    }

    private func current() async -> (any SemanticEmbedder)? {
        if let embedder { return embedder }
        if let setup { return await setup.value }
        let ask = !askedForAssets
        askedForAssets = true
        let task = Task.detached(priority: .utility) { () -> (any SemanticEmbedder)? in
            if let contextual = ContextualEmbedder() { return contextual }
            // The contextual model's files come with macOS on demand; ask once, use the sentence
            // model meanwhile. The next launch switches over and rebuilds the index once.
            if ask { Task.detached(priority: .background) { _ = await ContextualEmbedder.requestAssets() } }
            return SentenceEmbedder.preferred()
        }
        setup = task
        let made = await task.value
        setup = nil
        embedder = made
        modelID = made?.modelID ?? modelID
        scheduleUnload()
        return made
    }

    private func scheduleUnload() {
        unload?.cancel()
        unload = Task { [weak self] in
            try? await Task.sleep(for: Self.keepLoaded)
            guard !Task.isCancelled else { return }
            await self?.release()
        }
    }

    private func release() { embedder = nil }
}

/// Reads whether the Mac is plugged in, idle, in Low Power Mode or hot.
enum SystemConditions {
    static func current() -> IndexingConditions {
        IndexingConditions(
            isOnACPower: isOnACPower(),
            idleSeconds: CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!),
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermal: thermal(ProcessInfo.processInfo.thermalState)
        )
    }

    private static func isOnACPower() -> Bool {
        // A Mac without a battery may report nothing: it's always plugged in.
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue()
        else { return true }
        return (source as String) == kIOPSACPowerValue
    }

    private static func thermal(_ state: ProcessInfo.ThermalState) -> IndexingConditions.Thermal {
        switch state {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .serious
        }
    }
}
