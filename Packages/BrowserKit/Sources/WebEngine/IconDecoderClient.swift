import BrowserCore
import Foundation
import IconDecoding

/// Sends site icon bytes, and full-page screenshots' PDFs, to the sandboxed `IconDecoder` XPC
/// service and gets pixels or a PNG back. When the service is missing, crashes or takes too long,
/// the answer is nil (the site keeps its placeholder, the screenshot fails): Koru never falls back
/// to decoding the bytes in the app.
@MainActor
final class IconDecoderClient {
    static let timeout: Duration = .seconds(5)
    /// A long page's PDF takes a while to draw.
    static let pdfTimeout: Duration = .seconds(30)

    private var connection: NSXPCConnection?
    /// Bumped when a connection is dropped, so a late timeout doesn't drop its successor.
    private var generation = 0

    func decode(_ data: Data) async -> IconPixels? {
        guard !data.isEmpty, data.count <= IconPixels.maxSourceBytes else { return nil }
        let answer = await call(timeout: Self.timeout) { proxy, reply in
            proxy.decode(data, maxSide: IconPixels.maxSide, reply: reply)
        }
        return answer.flatMap { IconPixels(width: $0.width, height: $0.height, rgba: $0.data) }
    }

    /// Every page of a PDF WebKit made, drawn top to bottom into one PNG, with its size in pixels.
    func renderPDF(_ data: Data, preferredScale: Double) async -> (png: Data, width: Int, height: Int)? {
        guard !data.isEmpty else { return nil }
        let answer = await call(timeout: Self.pdfTimeout) { proxy, reply in
            proxy.renderPDF(data, preferredScale: preferredScale, reply: reply)
        }
        return answer.map { ($0.data, $0.width, $0.height) }
    }

    private func call(
        timeout: Duration,
        _ send: (any IconDecoding, @escaping @Sendable (Data?, Int, Int) -> Void) -> Void
    ) async -> DecoderAnswer? {
        let reply = DecoderReply()
        let proxy = currentConnection().remoteObjectProxyWithErrorHandler { _ in
            _ = reply.finish(nil)
        } as? any IconDecoding
        guard let proxy else { return nil }
        let generation = generation
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: timeout)
            // A decoder that hangs holds the connection's queue: the next calls get a new one.
            if reply.finish(nil) { self?.dropConnection(generation) }
        }
        send(proxy) { data, width, height in
            _ = reply.finish(data.map { DecoderAnswer(data: $0, width: width, height: height) })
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

/// What the service sent back: pixels or a PNG, and the size in pixels.
private struct DecoderAnswer: Sendable {
    let data: Data
    let width: Int
    let height: Int
}

/// One answer from the service, whichever comes first: the reply, an error or the timeout.
/// The reply can arrive before anyone waits for it, so the value is kept until then.
private final class DecoderReply: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    private var result: DecoderAnswer?
    private var continuation: CheckedContinuation<DecoderAnswer?, Never>?

    /// True for the call that gave the answer, false when one was already given.
    @discardableResult
    func finish(_ value: DecoderAnswer?) -> Bool {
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

    func value() async -> DecoderAnswer? {
        await withCheckedContinuation { (continuation: CheckedContinuation<DecoderAnswer?, Never>) in
            start(continuation)
        }
    }

    private func start(_ continuation: CheckedContinuation<DecoderAnswer?, Never>) {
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
