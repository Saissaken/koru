import Foundation

/// Resumes a continuation once: with the answer, or with an error when time runs out.
@MainActor
final class Once<T: Sendable> {
    private var continuation: CheckedContinuation<T, any Error>?
    private let timeout: Duration
    private let timeoutError: any Error
    /// Sleeps until the timeout; cancelled once there's an answer, so no task is left behind per call.
    private var timer: Task<Void, Never>?

    init(timeout: Duration, _ timeoutError: any Error) {
        self.timeout = timeout
        self.timeoutError = timeoutError
    }

    func start(_ continuation: CheckedContinuation<T, any Error>) {
        self.continuation = continuation
        timer = Task { @MainActor [weak self, timeout] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled, let self else { return }
            self.finish(.failure(self.timeoutError))
        }
    }

    func finish(_ result: Result<T, any Error>) {
        timer?.cancel()
        timer = nil
        continuation?.resume(with: result)
        continuation = nil
    }
}
