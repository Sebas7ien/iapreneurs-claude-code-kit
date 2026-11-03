import AVFoundation
import XCTest
@testable import JarvisCore

/// Synthetic end-to-end check of VAD → Whisper → WakeWordMatcher using `say`.
/// Run with JARVIS_LIVE_STT=1 (loads the Whisper model).
final class WakePipelineLiveTests: XCTestCase {
    private func speech(_ text: String, voice: String) throws -> [Float] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-v", voice, "--file-format=WAVE", "--data-format=LEF32@16000", "-o", url.path, text]
        try say.run()
        say.waitUntilExit()
        let file = try AVAudioFile(forReading: url)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }

    private func pause(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(seconds * 16_000)) }

    func testWakeWordPipeline() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_STT"] != nil)
        let transcriber = Transcriber()
        let matcher = WakeWordMatcher()
        let cases: [(text: String, voice: String, expectedCommand: String?)] = [
            ("Hey Jarvis, quelle heure est-il ?", "Thomas", "quelle heure"),
            ("Hey Jarvis, what time is it?", "Samantha", "what time"),
            ("Quelle heure est-il ?", "Thomas", nil),
            ("Le service est ouvert jusqu'à midi.", "Thomas", nil),
        ]
        // All phrases in one continuous stream, separated by silence, like a real room.
        var stream = pause(2)
        for c in cases { stream += try speech(c.text, voice: c.voice) + pause(2) }
        var vad = EnergyVAD()
        let utterances = vad.process(stream)
        XCTAssertEqual(utterances.count, cases.count, "VAD should isolate each phrase")
        for (utterance, expected) in zip(utterances, cases) {
            let heard = try await transcriber.transcribe(utterance)
            let match = matcher.match(heard.text)
            print("LIVE: [\(heard.language)] \(heard.text) → \(match.map { "WAKE command='\($0.command)'" } ?? "ignored")")
            if let command = expected.expectedCommand {
                XCTAssertNotNil(match, heard.text)
                XCTAssertTrue(match?.command.lowercased().contains(command) ?? false, heard.text)
            } else {
                XCTAssertNil(match, heard.text)
            }
        }
        // Pure silence must never reach the STT.
        var silentVAD = EnergyVAD()
        XCTAssertTrue(silentVAD.process(pause(600)).isEmpty)
    }
}
