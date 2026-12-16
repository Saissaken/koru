#if DEBUG
import BrowserCore
import Foundation

/// Smoke checks that live in their own `SmokeTest+<Feature>.swift` file, so SmokeTest.swift
/// doesn't grow with every feature. Each file adds `static func check<Feature>(model:)` in an
/// `extension SmokeTest`, uses `expect` and `waitUntil` like the rest, and closes the tabs it opens.
extension SmokeTest {
    /// Runs after the checks in SmokeTest.swift. One call per line, sorted by feature name.
    static func checkFeatureFiles(model: BrowserModel) async throws {
    }
}
#endif
