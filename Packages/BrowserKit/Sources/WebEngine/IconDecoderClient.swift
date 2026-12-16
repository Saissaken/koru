import BrowserCore
import Foundation
import IconDecoding

/// Sends site icon bytes to the sandboxed `IconDecoder` XPC service and gets pixels back.
/// When the service is missing, crashes or takes too long, the answer is nil and the site keeps
/// its placeholder: Koru never falls back to decoding the bytes in the app.
@MainActor
final class IconDecoderClient {
    static let timeout: Duration = .seconds(5)

    private var connection: NSXPCConnection?
    /// Bumped when a connection is dropped, so a late timeout doesn't drop its successor.
    private var generation = 0

    func decode(_ data: Data) async -> IconPixels? {
        guard !data.isEmpty, data.count <= IconPixels.maxSourceBytes else { return nil }
        let reply = DecoderReply()
        let proxy = currentConnection().remoteObjectProxyWithErrorHandler { _ in
            _ = reply.finish(nil)
        } as? any IconDecoding
        guard let proxy else { return nil }
        let generation = generation
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.timeout)
            // A decoder that hangs holds the connection's queue: the next icons get a new one.
            if reply.finish(nil) { self?.dropConnection(generation) }
        }
        proxy.decode(data, maxSide: IconPixels.maxSide) { pixels, width, height in
            _ = reply.finish(pixels.flatMap { IconPixels(width: width, height: height, rgba: $0) })
        }
        return await reply.value()
    }

    private func currentConnection() -> NSXPCConnection {
        if let connection { return connection }
        let connection = NSXPCConnection(serviceName: IconDecoderService.name)
        connection.remoteObjectInterface = NSXPCInterface(with: IconDecoding.self)
        connection.resume()
        self.connection = connection
        return connection
    }

    private func dropConnection(_ generation: Int) {
        guard generation == self.generation else { return }
        connection?.invalidate()
        connection = nil
        self.generation += 1
    }
}

/// One answer from the service, whichever comes first: the reply, an error or the timeout.
/// The reply can arrive before anyone waits for it, so the value is kept until then.
private final class DecoderReply: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    private var result: IconPixels?
    private var continuation: CheckedContinuation<IconPixels?, Never>?

    /// True for the call that gave the answer, false when one was already given.
    @discardableResult
    func finish(_ value: IconPixels?) -> Bool {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return false
        }
        finished = true
        result = value
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(returning: value)
        return true
    }

    func value() async -> IconPixels? {
        await withCheckedContinuation { (continuation: CheckedContinuation<IconPixels?, Never>) in
            start(continuation)
        }
    }

    private func start(_ continuation: CheckedContinuation<IconPixels?, Never>) {
        lock.lock()
        guard finished else {
            self.continuation = continuation
            lock.unlock()
            return
        }
        let value = result
        lock.unlock()
        continuation.resume(returning: value)
    }
}
