import AVFoundation

/// Synthesizes speech to audio bytes (Phonon via Ollama).
public protocol SpeechSynthesizing: Sendable {
    func speech(text: String, voice: String) async throws -> Data
}

extension PhononClient: SpeechSynthesizing {}

/// Plays synthesized audio and returns when it ends (or is stopped); throws when the audio is unreadable.
@MainActor
public protocol AudioPlaying: AnyObject {
    func play(_ data: Data) async throws
    func stop()
}

/// Speaks text with the system voice and returns when it ends (or is stopped).
@MainActor
public protocol SystemSpeaking: AnyObject {
    func speak(_ text: String, language: String) async
    func stop()
}

/// Speaks text: English through Phonon when enabled, everything else (and any Phonon failure) with the system voice.
@MainActor
public final class Speaker {
    private let system: any SystemSpeaking
    private let player: any AudioPlaying
    private let makeSynthesizer: @MainActor () -> any SpeechSynthesizing
    private let phononEnabled: @MainActor () -> Bool
    private let englishVoice: @MainActor () -> String
    /// Bumped by `stop()` so a synthesis still in flight is dropped instead of played.
    private var generation = 0
    /// Syntheses started ahead of playback, by sentence.
    private var pending: [String: Task<Data, Error>] = [:]

    public init(
        system: (any SystemSpeaking)? = nil,
        player: (any AudioPlaying)? = nil,
        makeSynthesizer: @escaping @MainActor () -> any SpeechSynthesizing = {
            PhononClient(model: PhononSettings.model())
        },
        phononEnabled: @escaping @MainActor () -> Bool = { PhononSettings.isEnabled() },
        englishVoice: @escaping @MainActor () -> String = { PhononSettings.englishVoice() }
    ) {
        self.system = system ?? SystemVoice()
        self.player = player ?? AudioFilePlayer()
        self.makeSynthesizer = makeSynthesizer
        self.phononEnabled = phononEnabled
        self.englishVoice = englishVoice
    }

    /// Starts synthesizing `text` now so that `speak` finds the audio ready (English with Phonon only).
    public func prefetch(_ text: String, language: String) {
        guard usesPhonon(language), pending[text] == nil else { return }
        pending[text] = synthesis(of: text)
    }

    /// Synthesizes a short phrase so the first real answer skips Phonon's cold start (about 3 s).
    public func warmUp() {
        guard phononEnabled() else { return }
        let task = synthesis(of: "Hello.")
        Task { _ = try? await task.value }
    }

    /// Speaks `text` and returns when playback finishes (or is stopped).
    public func speak(_ text: String, language: String) async {
        halt()
        guard usesPhonon(language) else {
            pending[text]?.cancel()
            pending[text] = nil
            await system.speak(text, language: language)
            return
        }
        let ticket = generation
        let task = pending.removeValue(forKey: text) ?? synthesis(of: text)
        do {
            let audio = try await task.value
            guard ticket == generation else { return }
            try await player.play(audio)
        } catch {
            guard ticket == generation else { return }
            await system.speak(text, language: language)
        }
    }

    /// Stops playback and drops every synthesis still waiting.
    public func stop() {
        halt()
        for task in pending.values { task.cancel() }
        pending.removeAll()
    }

    private func halt() {
        generation += 1
        player.stop()
        system.stop()
    }

    private func usesPhonon(_ language: String) -> Bool {
        language == "en" && phononEnabled()
    }

    private func synthesis(of text: String) -> Task<Data, Error> {
        let synthesizer = makeSynthesizer()
        let voice = englishVoice()
        return Task { try await synthesizer.speech(text: text, voice: voice) }
    }
}

/// System voice (AVSpeechSynthesizer) matching the language (`fr` / `en`).
@MainActor
final class SystemVoice: NSObject, SystemSpeaking, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var continuation: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, language: String) async {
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

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func finish() {
        continuation?.resume()
        continuation = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finish() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finish() }
    }
}

enum AudioPlaybackError: Error { case unreadable }

/// Plays WAV bytes with AVAudioPlayer.
@MainActor
final class AudioFilePlayer: NSObject, AudioPlaying, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private var continuation: CheckedContinuation<Void, Never>?

    func play(_ data: Data) async throws {
        stop()
        guard let player = try? AVAudioPlayer(data: data), player.prepareToPlay() else {
            throw AudioPlaybackError.unreadable
        }
        player.delegate = self
        self.player = player
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            if !player.play() { finish() }
        }
    }

    func stop() {
        player?.stop()
        finish()
    }

    private func finish() {
        player = nil
        continuation?.resume()
        continuation = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.finish() }
    }
}
