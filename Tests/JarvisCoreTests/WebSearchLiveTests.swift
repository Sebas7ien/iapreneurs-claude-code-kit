import AVFoundation
import XCTest
@testable import JarvisCore

/// Phase 3 bench: `say` → Whisper → wake word → Ollama tool choice, then (with a Keychain key) a real Sonar call.
/// Run with JARVIS_LIVE_TOOLS=1 (needs Ollama with the model loaded, and the Whisper model).
final class WebSearchLiveTests: XCTestCase {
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

    func testToolChoiceAndSonarCost() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_TOOLS"] != nil)
        let cases: [(text: String, voice: String, lang: String, tool: String?)] = [
            ("Jarvis, quel temps fait-il à Paris aujourd'hui ?", "Thomas", "fr", "web_search"),
            ("Jarvis, cherche les dernières nouvelles sur la Ligue des champions.", "Thomas", "fr", "web_search"),
            ("Jarvis, quel est le cours du Bitcoin en ce moment ?", "Thomas", "fr", "web_search"),
            ("Jarvis, quelle est la capitale de l'Australie ?", "Thomas", "fr", nil),
            ("Jarvis, raconte-moi une blague courte.", "Thomas", "fr", nil),
            ("Jarvis, what's the latest news about Apple?", "Samantha", "en", "web_search"),
            ("Jarvis, search the web for the score of the last Lakers game.", "Samantha", "en", "web_search"),
            ("Jarvis, what's the weather in London right now?", "Samantha", "en", "web_search"),
            ("Jarvis, what is the capital of Canada?", "Samantha", "en", nil),
            ("Jarvis, explain what a VPN is in one sentence.", "Samantha", "en", nil),
        ]
        let transcriber = Transcriber()
        try await transcriber.prepare()
        let matcher = WakeWordMatcher()
        let registry = ActionRegistry([OpenAppAction(), TodayAgendaAction(), WebSearchAction()])
        let client = OllamaClient(model: OllamaSettings.model())
        let key = KeychainSecretStore().get(KeychainSecretStore.openRouterAccount)
        _ = try await client.reply(to: "ok")  // warm up

        var correct = 0
        var localLatencies: [Double] = []
        var totalCost = 0.0, totalTokens = 0, searches = 0
        for c in cases {
            let samples = try speech(c.text, voice: c.voice)
            let t0 = Date()
            let heard = try await transcriber.transcribe(samples)
            let command = matcher.match(heard.text)?.command ?? heard.text
            var chosen: String?
            var query = ""
            var firstText: Double?
            for try await event in client.events(messages: [ChatMessage(role: "user", content: command)], tools: registry.tools) {
                switch event {
                case .text: if firstText == nil { firstText = Date().timeIntervalSince(t0) }
                case .toolCall(let name, let args):
                    chosen = name
                    query = args["query"]?.stringValue ?? ""
                }
            }
            let ok = chosen == c.tool
            if ok { correct += 1 }
            if chosen == nil, let firstText { localLatencies.append(firstText) }
            var searchInfo = ""
            if chosen == "web_search", let key, !query.isEmpty {
                let s0 = Date()
                let answer = try await OpenRouterClient(apiKey: key).answer(query: query, language: heard.language)
                let dt = Date().timeIntervalSince(s0)
                searches += 1
                totalCost += answer.cost ?? 0
                totalTokens += (answer.promptTokens ?? 0) + (answer.completionTokens ?? 0)
                searchInfo = String(format: " | sonar %.2f s, %d+%d tokens, $%.5f | %@", dt, answer.promptTokens ?? 0,
                                    answer.completionTokens ?? 0, answer.cost ?? 0, WebSearchAction.clean(answer.text))
            }
            print("BENCH | \(c.text) | heard: \(heard.text) | \(chosen ?? "—") q=\(query) | \(ok ? "✅" : "❌")\(searchInfo)")
        }
        print("BENCH correct: \(correct)/\(cases.count)")
        print("BENCH local first-text latencies (stt+llm): \(localLatencies.map { String(format: "%.2f", $0) })")
        if searches > 0 {
            print(String(format: "BENCH sonar: %d searches, %d tokens, $%.5f total, $%.5f avg", searches, totalTokens, totalCost, totalCost / Double(searches)))
        } else {
            print("BENCH sonar: skipped (no OpenRouter key in the Keychain)")
        }
        XCTAssertGreaterThanOrEqual(correct, 9)
    }
}
