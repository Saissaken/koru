import Foundation

/// Where problems saving or reading the app's files are reported, instead of being swallowed.
/// The core imports only Foundation, so the app sets a handler that logs with `os.Logger`.
public final class SaveProblems: @unchecked Sendable {
    public enum Kind: String, Sendable {
        /// A file couldn't be written, or its folder created.
        case write
        /// A file couldn't be removed.
        case remove
        /// A value couldn't be encoded, so nothing was written.
        case encode
        /// A file couldn't be read and was moved aside.
        case setAside
        /// A file from a newer Koru was copied aside before being saved over.
        case keptCopy
    }

    public typealias Handler = @Sendable (Kind, URL, (any Error)?) -> Void

    /// The one the app's stores and `BackgroundFileWriter` report to.
    public static let shared = SaveProblems()

    private let lock = NSLock()
    // Guarded by `lock`.
    private var handler: Handler?

    public init() {}

    /// Sets what is done with each problem. Called once at launch.
    public func setHandler(_ handler: @escaping Handler) {
        lock.lock()
        self.handler = handler
        lock.unlock()
    }

    public func report(_ kind: Kind, _ url: URL, _ error: (any Error)? = nil) {
        lock.lock()
        let handler = handler
        lock.unlock()
        handler?(kind, url, error)
    }
}
