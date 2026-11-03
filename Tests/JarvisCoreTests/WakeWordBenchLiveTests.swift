import XCTest
@testable import JarvisCore

/// Interactive bench: the user reads each prompt aloud into the Mac microphone and the raw
/// Whisper transcription is logged to docs/plans/phase-6-bench.md.
/// Run with JARVIS_LIVE_STT=1 from a terminal that has microphone access, and speak when prompted.
final class WakeWordBenchLiveTests: XCTestCase {
    private let word = ProcessInfo.processInfo.environment["JARVIS_BENCH_WORD"] ?? "Mac"

    private var trials: [(label: String, phrase: String)] {
        let base: [(label: String, phrase: String)] =
            (1...10).map { _ in ("FR", "\(word), quelle heure est-il ?") }
            + (1...10).map { _ in ("EN", "\(word), what's on my agenda?") }
            + (1...3).map { _ in ("Hey FR", "Hey \(word), quelle heure est-il ?") }
            + (1...2).map { _ in ("Hey EN", "Hey \(word), what's on my agenda?") }
        if word == "Hey Jarvis" {
            return (1...10).map { _ in ("FR", "Hey Jarvis, quelle heure est-il ?") }
                + (1...10).map { _ in ("EN", "Hey Jarvis, what's on my agenda?") }
        }
        guard word == "Mac" else { return base }
        return base
            + (1...3).map { _ in ("Dis FR", "Dis Mac, quelle heure est-il ?") }
            + (1...2).map { _ in ("Dis EN", "Dis Mac, what's on my agenda?") }
    }

    private func cue() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        p.arguments = ["/System/Library/Sounds/Tink.aiff"]
        try? p.run()
        p.waitUntilExit()
    }

    func testRecordWakeWordVariants() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_STT"] != nil)
        guard await MicRecorder.requestAccess() else { throw XCTSkip("Microphone access denied") }
        let transcriber = Transcriber()
        try await transcriber.prepare()
        var lines: [String] = []
        for (index, trial) in trials.enumerated() {
            print("BENCH \(index + 1)/\(trials.count) [\(trial.label)] say after the beep: \(trial.phrase)")
            try await Task.sleep(for: .seconds(1))
            let recorder = MicRecorder()
            cue()
            try recorder.start()
            try await Task.sleep(for: .seconds(6))
            let samples = recorder.stop() + [Float](repeating: 0, count: 16_000)
            var vad = EnergyVAD()
            var heard: [String] = []
            for utterance in vad.process(samples) {
                heard.append(try await transcriber.transcribe(utterance).text)
            }
            let raw = heard.isEmpty ? "(no speech detected)" : heard.joined(separator: " | ")
            print("BENCH heard: \(raw)")
            lines.append("| \(index + 1) | \(trial.label) | \(trial.phrase) | \(raw) |")
        }
        let table = "| # | Cas | Phrase lue | Transcription brute |\n|---|-----|------------|---------------------|\n"
            + lines.joined(separator: "\n") + "\n"
        let out = ProcessInfo.processInfo.environment["JARVIS_BENCH_OUT"] ?? "tmp/phase-6-bench-raw.md"
        try table.write(toFile: out, atomically: true, encoding: .utf8)
        print("BENCH written to \(out)")
    }

    /// Diagnostic: per-100 ms RMS envelope, VAD segmentation, and whole-buffer vs VAD transcription.
    func testDiagnoseCapture() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_STT"] != nil)
        guard await MicRecorder.requestAccess() else { throw XCTSkip("Microphone access denied") }
        let transcriber = Transcriber()
        try await transcriber.prepare()
        var report = ""
        let phrases = ["Mac, quelle heure est-il ?", "Mac, what's on my agenda?", "Mac, quelle heure est-il ?",
                       "Mac, what's on my agenda?", "Mac, ouvre Safari", "Mac, what time is it?"]
        for (i, phrase) in phrases.enumerated() {
            print("DIAG \(i + 1)/\(phrases.count) say after the beep: \(phrase)")
            try await Task.sleep(for: .seconds(1))
            let recorder = MicRecorder()
            cue()
            try recorder.start()
            try await Task.sleep(for: .seconds(4))
            let samples = recorder.stop()
            let padded = samples + [Float](repeating: 0, count: 16_000)
            let lv = MicRecorder.levels(of: samples)
            let env = stride(from: 0, to: samples.count - 1600, by: 1600).map { start -> String in
                let chunk = Array(samples[start..<start + 1600])
                return String(format: "%.3f", MicRecorder.levels(of: chunk).rms)
            }
            var vad = EnergyVAD()
            let utts = vad.process(padded)
            let whole = try await transcriber.transcribe(padded).text
            var viaVAD: [String] = []
            for u in utts { viaVAD.append(try await transcriber.transcribe(u).text) }
            report += "## \(i + 1) \(phrase)\n- samples: \(samples.count) (\(MicRecorder.duration(of: samples)) s), rms \(lv.rms), peak \(lv.peak)\n"
            report += "- envelope/100ms: \(env.joined(separator: " "))\n"
            report += "- VAD utterances: \(utts.map { String(format: "%.2fs", MicRecorder.duration(of: $0)) })\n"
            report += "- whole buffer: \(whole)\n- via VAD: \(viaVAD)\n\n"
        }
        try report.write(toFile: "tmp/phase-6-diag.md", atomically: true, encoding: .utf8)
        print("DIAG written")
    }
}
