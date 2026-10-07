import AVFoundation

/// Speaks text with the system voice matching the language (`fr` / `en`).
@MainActor
public final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var continuation: CheckedContinuation<Void, Never>?

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Speaks `text` and returns when playback finishes (or is stopped).
    public func speak(_ text: String, language: String) async {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        let candidates = AVSpeechSynthesisVoice.speechVoices().map {
            VoiceCandidate(identifier: $0.identifier, language: $0.language, quality: $0.quality.rawValue, name: $0.name)
        }
        let preferred = PracticeSettings.voiceIdentifier(language: language)
        if let choice = VoiceSelector.select(language: language, from: candidates, preferred: preferred) {
            utterance.voice = AVSpeechSynthesisVoice(identifier: choice.identifier)
        }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            synthesizer.speak(utterance)
        }
    }

    public func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func finish() {
        continuation?.resume()
        continuation = nil
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finish() }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finish() }
    }
}
