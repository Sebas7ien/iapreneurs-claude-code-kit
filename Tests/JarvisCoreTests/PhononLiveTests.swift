import AVFoundation
import XCTest
@testable import JarvisCore

/// Measures Phonon latency against a running Ollama (`ollama pull phonon`) and the gap between chained sentences.
/// Run with JARVIS_LIVE_TTS=1. The sentences are played aloud.
@MainActor
final class PhononLiveTests: XCTestCase {
    private let sentences = [
        "Hello, I am Jarvis.", "The weather is nice today.", "You have two meetings this afternoon.",
        "Let me check that for you.", "I opened the application.", "Your next event starts at three.",
        "That is a great question.", "Here is a short summary.", "Please repeat that slowly.", "All done, anything else?",
    ]

    private func requireLive() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_TTS"] != nil)
    }

    func testLatencyOfTenEnglishSentences() async throws {
        try requireLive()
        let client = PhononClient()
        _ = try await client.speech(text: "Warm up.", voice: PhononSettings.defaultEnglishVoice)
        var times: [Double] = []
        for sentence in sentences {
            let start = ContinuousClock.now
            let audio = try await client.speech(text: sentence, voice: PhononSettings.defaultEnglishVoice)
            XCTAssertFalse(audio.isEmpty)
            let d = ContinuousClock.now - start
            times.append(Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18)
        }
        let sorted = times.sorted()
        print("PHONON LATENCY warm (s): min \(sorted.first!) median \(sorted[sorted.count / 2]) max \(sorted.last!)")
        XCTAssertLessThan(sorted.last!, 3)
    }

    func testUnreachableOllamaFallsBackToSystemVoice() async throws {
        try requireLive()
        let unreachable = PhononClient(baseURL: URL(string: "http://localhost:9")!)
        let speaker = Speaker(makeSynthesizer: { unreachable })
        let start = ContinuousClock.now
        await speaker.speak("Phonon is off, this is the system voice.", language: "en")
        let d = ContinuousClock.now - start
        // Returning after ~2 s of audible speech proves the fallback spoke instead of staying silent.
        print("FALLBACK spoke for \(d)")
        XCTAssertGreaterThan(d, .seconds(1))
    }

    func testGapBetweenChainedSentences() async throws {
        try requireLive()
        let recorder = TimedPlayer()
        let speaker = Speaker(player: recorder)
        speaker.warmUp()
        try await Task.sleep(for: .seconds(4))
        for sentence in sentences.prefix(4) { speaker.prefetch(sentence, language: "en") }
        for sentence in sentences.prefix(4) { await speaker.speak(sentence, language: "en") }
        let gaps = zip(recorder.ends, recorder.starts.dropFirst()).map { $1 - $0 }
        print("PHONON GAPS between sentences (s): \(gaps)")
        XCTAssertEqual(gaps.count, 3)
        XCTAssertLessThan(gaps.max() ?? 99, 0.5)
    }
}

@MainActor
private final class TimedPlayer: AudioPlaying {
    private let real = AudioFilePlayer()
    var starts: [Double] = []
    var ends: [Double] = []
    private func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
    func play(_ data: Data) async throws {
        starts.append(now())
        try await real.play(data)
        ends.append(now())
    }
    func stop() { real.stop() }
}
