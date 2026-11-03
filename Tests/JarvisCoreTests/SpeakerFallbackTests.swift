import XCTest
@testable import JarvisCore

@MainActor
final class FakeSystem: SystemSpeaking {
    var spoken: [(String, String)] = []
    var stops = 0
    func speak(_ text: String, language: String) async { spoken.append((text, language)) }
    func stop() { stops += 1 }
}

@MainActor
final class FakePlayer: AudioPlaying {
    var played: [Data] = []
    var stops = 0
    var error: Error?
    func play(_ data: Data) async throws {
        if let error { throw error }
        played.append(data)
    }
    func stop() { stops += 1 }
}

private struct FakeSynth: SpeechSynthesizing {
    var result: Result<Data, Error>
    var onCall: (@Sendable (String, String) -> Void)?
    func speech(text: String, voice: String) async throws -> Data {
        onCall?(text, voice)
        return try result.get()
    }
}

@MainActor
final class SpeakerFallbackTests: XCTestCase {
    private let audio = Data([1, 2, 3])
    private let system = FakeSystem()
    private let player = FakePlayer()

    private func speaker(_ synth: FakeSynth, enabled: Bool = true) -> Speaker {
        Speaker(system: system, player: player, makeSynthesizer: { synth }, phononEnabled: { enabled },
                englishVoice: { "Elodie-Rose" })
    }

    func testEnglishPlaysPhononAudio() async {
        await speaker(FakeSynth(result: .success(audio))).speak("Hello", language: "en")
        XCTAssertEqual(player.played, [audio])
        XCTAssertTrue(system.spoken.isEmpty)
    }

    func testEnglishRequestsConfiguredVoice() async {
        nonisolated(unsafe) var request: (String, String)?
        let synth = FakeSynth(result: .success(audio), onCall: { request = ($0, $1) })
        await speaker(synth).speak("Hello", language: "en")
        XCTAssertEqual(request?.0, "Hello")
        XCTAssertEqual(request?.1, "Elodie-Rose")
    }

    func testFrenchNeverCallsPhonon() async {
        nonisolated(unsafe) var called = false
        let synth = FakeSynth(result: .success(audio), onCall: { _, _ in called = true })
        await speaker(synth).speak("Bonjour", language: "fr")
        XCTAssertFalse(called)
        XCTAssertEqual(system.spoken.map(\.0), ["Bonjour"])
        XCTAssertTrue(player.played.isEmpty)
    }

    func testDisabledPhononUsesSystemVoice() async {
        await speaker(FakeSynth(result: .success(audio)), enabled: false).speak("Hello", language: "en")
        XCTAssertEqual(system.spoken.map(\.0), ["Hello"])
        XCTAssertTrue(player.played.isEmpty)
    }

    func testPhononErrorFallsBackToSystemVoice() async {
        await speaker(FakeSynth(result: .failure(PhononError.unreachable))).speak("Hello", language: "en")
        XCTAssertEqual(system.spoken.map(\.0), ["Hello"])
        XCTAssertEqual(system.spoken.map(\.1), ["en"])
    }

    func testUnreadableAudioFallsBackToSystemVoice() async {
        player.error = NSError(domain: "audio", code: 1)
        await speaker(FakeSynth(result: .success(audio))).speak("Hello", language: "en")
        XCTAssertEqual(system.spoken.map(\.0), ["Hello"])
    }

    func testStopStopsBothPlayers() {
        speaker(FakeSynth(result: .success(audio))).stop()
        XCTAssertEqual(player.stops, 1)
        XCTAssertEqual(system.stops, 1)
    }
}

/// Records synthesis calls and whether a call was cancelled while waiting.
private final class SlowSynth: SpeechSynthesizing, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [String] = []
    private var _cancelled = 0
    var calls: [String] { lock.withLock { _calls } }
    var cancelled: Int { lock.withLock { _cancelled } }
    let delay: Duration
    init(delay: Duration = .zero) { self.delay = delay }

    func speech(text: String, voice: String) async throws -> Data {
        lock.withLock { _calls.append(text) }
        do { try await Task.sleep(for: delay) } catch {
            lock.withLock { _cancelled += 1 }
            throw error
        }
        return Data([9])
    }
}

@MainActor
final class SpeakerPrefetchTests: XCTestCase {
    private let system = FakeSystem()
    private let player = FakePlayer()

    private func speaker(_ synth: SlowSynth) -> Speaker {
        Speaker(system: system, player: player, makeSynthesizer: { synth }, phononEnabled: { true },
                englishVoice: { "Elodie-Rose" })
    }

    func testPrefetchStartsSynthesisBeforeSpeak() async {
        let synth = SlowSynth()
        let speaker = speaker(synth)
        speaker.prefetch("Second.", language: "en")
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(synth.calls, ["Second."])
        await speaker.speak("Second.", language: "en")
        XCTAssertEqual(synth.calls, ["Second."], "speak reuses the prefetched audio")
        XCTAssertEqual(player.played.count, 1)
    }

    func testPrefetchIgnoresFrench() {
        let synth = SlowSynth()
        speaker(synth).prefetch("Bonjour.", language: "fr")
        XCTAssertTrue(synth.calls.isEmpty)
    }

    func testStopCancelsPendingSyntheses() async {
        let synth = SlowSynth(delay: .seconds(30))
        let speaker = speaker(synth)
        speaker.prefetch("One.", language: "en")
        speaker.prefetch("Two.", language: "en")
        try? await Task.sleep(for: .milliseconds(50))
        speaker.stop()
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(synth.cancelled, 2)
    }

    func testWarmUpSynthesizesOnce() async {
        let synth = SlowSynth()
        speaker(synth).warmUp()
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(synth.calls.count, 1)
    }
}
