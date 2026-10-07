import AVFoundation
import XCTest
@testable import JarvisCore

/// Synthetic end-to-end check: `say` → VAD → Whisper → wake word → Ollama tool choice → AppResolver.
/// Run with JARVIS_LIVE_TOOLS=1 (needs Ollama with the model loaded, and the Whisper model).
final class ToolCallingLiveTests: XCTestCase {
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

    func testToolChoiceOnTenPhrases() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_TOOLS"] != nil)
        let cases: [(text: String, voice: String, tool: String?)] = [
            ("Jarvis, ouvre Notes.", "Thomas", "open_app"),
            ("Jarvis, lance Safari.", "Thomas", "open_app"),
            ("Jarvis, qu'est-ce que j'ai aujourd'hui dans mon agenda ?", "Thomas", "today_agenda"),
            ("Jarvis, quelle est la capitale de l'Australie ?", "Thomas", nil),
            ("Jarvis, raconte-moi une blague courte.", "Thomas", nil),
            ("Jarvis, open Safari.", "Samantha", "open_app"),
            ("Jarvis, launch Visual Studio Code.", "Samantha", "open_app"),
            ("Jarvis, what's on my agenda today?", "Samantha", "today_agenda"),
            ("Jarvis, what is the capital of Canada?", "Samantha", nil),
            ("Jarvis, explain what a VPN is in one sentence.", "Samantha", nil),
        ]
        let transcriber = Transcriber()
        try await transcriber.prepare()
        let matcher = WakeWordMatcher()
        let registry = ActionRegistry([OpenAppAction(), TodayAgendaAction()])
        let resolver = AppResolver()
        let client = OllamaClient(model: OllamaSettings.model())
        // Warm up the model so the bench measures steady state.
        _ = try await client.reply(to: "ok")

        var correct = 0
        var rows: [String] = []
        for c in cases {
            let samples = try speech(c.text, voice: c.voice)
            let t0 = Date()
            let heard = try await transcriber.transcribe(samples)
            let sttTime = Date().timeIntervalSince(t0)
            let command = matcher.match(heard.text)?.command ?? heard.text
            var firstEvent: Double?
            var firstText: Double?
            var chosen: String?
            var detail = ""
            for try await event in client.events(messages: [ChatMessage(role: "user", content: command)], tools: registry.tools) {
                let t = Date().timeIntervalSince(t0)
                if firstEvent == nil { firstEvent = t }
                switch event {
                case .text: if firstText == nil { firstText = t }
                case .toolCall(let name, let args):
                    chosen = name
                    if name == "open_app", let app = args["name"]?.stringValue {
                        detail = " → \(resolver.resolve(app)?.name ?? "NOT FOUND (\(app))")"
                    }
                }
            }
            let ok = chosen == c.tool
            if ok { correct += 1 }
            let row = String(format: "| %@ | %@ | %@ | %.2f s | %.2f s | %@ |", c.text, heard.text, (chosen ?? "—") + detail,
                             sttTime, firstEvent ?? -1, ok ? "✅" : "❌")
            rows.append(row)
            print("BENCH \(row)")
        }
        print("BENCH correct: \(correct)/\(cases.count)")
        XCTAssertGreaterThanOrEqual(correct, 9)
    }
}
