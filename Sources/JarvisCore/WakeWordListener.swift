import Foundation

/// Continuous microphone listening: the VAD cuts the audio into utterances and
/// only those are published (the STT never sees silence).
public final class WakeWordListener: @unchecked Sendable {
    public let utterances: AsyncStream<[Float]>
    private let continuation: AsyncStream<[Float]>.Continuation
    private let recorder = MicRecorder()
    private let lock = NSLock()
    private var vad = EnergyVAD()
    private var paused = false

    public init() {
        (utterances, continuation) = AsyncStream<[Float]>.makeStream()
        recorder.onChunk = { [weak self] chunk in self?.handle(chunk) }
    }

    public func start() throws {
        try recorder.start(keepSamples: false)
    }

    public func stop() {
        _ = recorder.stop()
        lock.withLock { vad = EnergyVAD() }
    }

    /// While paused (the assistant is thinking or speaking) audio is dropped, so Jarvis never hears itself.
    public func setPaused(_ value: Bool) {
        lock.withLock {
            paused = value
            vad = EnergyVAD()
        }
    }

    private func handle(_ chunk: [Float]) {
        let done: [[Float]] = lock.withLock {
            paused ? [] : vad.process(chunk)
        }
        done.forEach { continuation.yield($0) }
    }
}
