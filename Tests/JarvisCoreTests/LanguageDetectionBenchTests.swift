import AVFoundation
import XCTest
@testable import JarvisCore

/// Phase 4 bench: 20 French + 20 English phrases synthesized with `say`, run through the real
/// Transcriber (Whisper + LanguageResolver). Run with JARVIS_LIVE_STT=1; prints one line per phrase.
final class LanguageDetectionBenchTests: XCTestCase {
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
        let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        // Like the VAD path, which keeps a little silence around each utterance.
        let padding = [Float](repeating: 0, count: 8_000)
        return padding + samples + padding
    }

    private let french: [(String, String)] = [
        ("Bonjour Jarvis", "Thomas"), ("Quelle heure est-il ?", "Thomas"), ("Ouvre Notes", "Thomas"),
        ("Merci", "Thomas"), ("Oui", "Thomas"), ("Non, annule", "Thomas"),
        ("Quel temps fait-il à Lyon demain ?", "Thomas"), ("Qu'est-ce que j'ai à mon agenda aujourd'hui ?", "Thomas"),
        ("Raconte-moi une blague courte.", "Thomas"), ("Peux-tu m'expliquer comment fonctionne un moteur électrique ?", "Thomas"),
        ("Ouvre Safari et cherche une recette de crêpes.", "Thomas"), ("Je voudrais écouter de la musique.", "Thomas"),
        ("Ouvre le mail de mon manager", "Thomas"), ("Fais un meeting avec l'équipe à quinze heures.", "Thomas"),
        ("Peux-tu me dire le score du match de foot ?", "Thomas"), ("J'ai un nouveau smartphone, il est génial.", "Thomas"),
        ("Lance le podcast que j'écoutais hier.", "Thomas"), ("Quel est le prix du Bitcoin aujourd'hui ?", "Thomas"),
        ("Mets un rappel pour le rendez-vous chez le dentiste.", "Thomas"), ("Est-ce que tu m'entends bien ?", "Thomas"),
    ]

    private let english: [(String, String)] = [
        ("Hello Jarvis", "Samantha"), ("What time is it?", "Samantha"), ("Open Notes", "Samantha"),
        ("Thanks", "Samantha"), ("Yes", "Samantha"), ("No, cancel that", "Samantha"),
        ("What is the weather like in London tomorrow?", "Daniel"), ("What do I have on my calendar today?", "Daniel"),
        ("Tell me a short joke.", "Daniel"), ("Can you explain how an electric motor works?", "Daniel"),
        ("Open Safari and search for a pancake recipe.", "Samantha"), ("I would like to listen to some music.", "Samantha"),
        ("I goed to the shop yesterday and buyed some bread.", "Samantha"), ("Let's practice English.", "Samantha"),
        ("Can you tell me the score of the football game?", "Daniel"), ("I just bought a new phone, it is great.", "Daniel"),
        ("Play the podcast I was listening to yesterday.", "Samantha"), ("What is the price of Bitcoin today?", "Daniel"),
        ("Set a reminder for my dentist appointment.", "Samantha"), ("Can you hear me well?", "Samantha"),
    ]

    func testLanguageDetectionBench() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_STT"] != nil)
        let transcriber = Transcriber()
        // Interleave FR and EN so the resolver's "previous language" fallback cannot hide an error.
        var cases: [(text: String, voice: String, expected: String)] = []
        for i in 0..<20 {
            cases.append((french[i].0, french[i].1, "fr"))
            cases.append((english[i].0, english[i].1, "en"))
        }
        var correct = 0
        for c in cases {
            let heard = try await transcriber.transcribe(try speech(c.text, voice: c.voice))
            let ok = heard.language == c.expected
            if ok { correct += 1 }
            print("BENCH \(ok ? "OK " : "KO ") expected=\(c.expected) got=\(heard.language) | \(c.text) | heard: \(heard.text)")
        }
        print("BENCH RESULT \(correct)/\(cases.count)")
        XCTAssertGreaterThanOrEqual(correct, 38)
    }
}
