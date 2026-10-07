import Foundation
import WhisperKit

public struct Transcription: Sendable {
    public let text: String
    public let language: String
}

/// Local speech-to-text (WhisperKit) with FR/EN detection.
public actor Transcriber {
    public static let modelName = "large-v3-v20240930_turbo_632MB"

    private var whisper: WhisperKit?
    private var resolver = LanguageResolver()

    public init() {}

    /// Downloads the model on first run, then loads it.
    public func prepare() async throws {
        guard whisper == nil else { return }
        whisper = try await WhisperKit(WhisperKitConfig(model: Self.modelName))
        // The first inference is slow (CoreML specialization): pay for it now, not on the first turn.
        _ = try? await whisper?.transcribe(audioArray: [Float](repeating: 0, count: 16_000))
    }

    public func transcribe(_ samples: [Float]) async throws -> Transcription {
        try await prepare()
        guard let whisper else { throw TranscriberError.notReady }
        let detected = try await whisper.detectLangauge(audioArray: samples)
        // Whisper returns only the detected language, as a log-probability.
        let confidence = exp(detected.langProbs[detected.language] ?? 0)
        let language = resolver.resolve(language: detected.language, confidence: confidence)
        let options = DecodingOptions(task: .transcribe, language: language, detectLanguage: false)
        let results = try await whisper.transcribe(audioArray: samples, decodeOptions: options)
        let text = results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return Transcription(text: text, language: language)
    }

    public enum TranscriberError: Error {
        case notReady
    }
}
