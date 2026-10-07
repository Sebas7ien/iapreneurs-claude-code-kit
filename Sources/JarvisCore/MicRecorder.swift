import AVFoundation

/// Records the default input as 16 kHz mono Float32 samples (the format WhisperKit expects).
public final class MicRecorder: @unchecked Sendable {
    public static let sampleRate: Double = 16_000

    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var keepSamples = true
    /// Called from the audio thread with each converted 16 kHz chunk.
    public var onChunk: (@Sendable ([Float]) -> Void)?

    public init() {}

    public static func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    public static var isAuthorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// `keepSamples: false` is for continuous listening: chunks go to `onChunk` only.
    public func start(keepSamples: Bool = true) throws {
        lock.withLock { samples.removeAll(); self.keepSamples = keepSamples }
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard let target = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 1, interleaved: false
        ), let converter = AVAudioConverter(from: inputFormat, to: target) else {
            throw RecorderError.formatUnavailable
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * Self.sampleRate / inputFormat.sampleRate) + 16
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            nonisolated(unsafe) var consumed = false
            nonisolated(unsafe) let source = buffer
            converter.convert(to: out, error: nil) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                consumed = true
                status.pointee = .haveData
                return source
            }
            guard let data = out.floatChannelData?[0] else { return }
            let chunk = Array(UnsafeBufferPointer(start: data, count: Int(out.frameLength)))
            if let self {
                if self.lock.withLock({ self.keepSamples }) {
                    self.lock.withLock { self.samples.append(contentsOf: chunk) }
                }
                self.onChunk?(chunk)
            }
        }
        try engine.start()
    }

    /// Stops recording and returns the captured 16 kHz mono samples.
    public func stop() -> [Float] {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        return lock.withLock { samples }
    }

    public static func duration(of samples: [Float]) -> Double {
        Double(samples.count) / sampleRate
    }

    /// Root-mean-square and peak amplitude (0...1), to tell speech from silence.
    public static func levels(of samples: [Float]) -> (rms: Float, peak: Float) {
        guard !samples.isEmpty else { return (0, 0) }
        let sumSquares = samples.reduce(0) { $0 + $1 * $1 }
        return ((sumSquares / Float(samples.count)).squareRoot(), samples.map(abs).max() ?? 0)
    }

    public enum RecorderError: Error {
        case formatUnavailable
    }
}
