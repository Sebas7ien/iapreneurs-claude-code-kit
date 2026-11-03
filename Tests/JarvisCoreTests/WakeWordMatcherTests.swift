import XCTest
@testable import JarvisCore

final class WakeWordMatcherTests: XCTestCase {
    private let matcher = WakeWordMatcher()

    func testExactWakeWordWithCommand() {
        XCTAssertEqual(matcher.match("Hey Jarvis, quelle heure est-il ?")?.command, "quelle heure est-il ?")
    }

    func testToleratesWhisperVariants() {
        for variant in ["Hey Jarvice, ouvre Safari", "Hey jarvis ouvre Safari", "Hey Jarvès, ouvre Safari",
                        "Hey Gervais, ouvre Safari", "Hey Djarvis, ouvre Safari", "Hey Jarvi's, ouvre Safari",
                        "Hey Chervis, ouvre Safari", "Hey Charvis, ouvre Safari", "Hey Gervis, ouvre Safari"] {
            XCTAssertEqual(matcher.match(variant)?.command, "ouvre Safari", variant)
        }
    }

    func testWakeWordAfterGreeting() {
        XCTAssertEqual(matcher.match("Hey Jarvis, what time is it?")?.command, "what time is it?")
    }

    func testWakeWordAloneGivesEmptyCommand() {
        XCTAssertEqual(matcher.match("Hey Jarvis.")?.command, "")
    }

    func testNoWakeWord() {
        for text in ["", "Quelle heure est-il ?", "Thank you.", "Le service est ouvert", "Harvest time is near", "Merci beaucoup", "Service, merci", "Mervin arrive"] {
            XCTAssertNil(matcher.match(text), text)
        }
    }

    func testWakeWordTooLateInSentenceIsIgnored() {
        XCTAssertNil(matcher.match("Je pensais que ce film parlait de Jarvis"))
    }

    // Real Whisper transcriptions of "Hey Jarvis, ..." recorded in docs/plans/phase-6-bench.md.
    func testBenchTranscriptionsTrigger() {
        for text in ["Hey Jarvis!", "Hey, Jarvis.", "Hey Jarvis", "Hey Javis!", "Et Jarvis, quelle heure est-il?"] {
            XCTAssertNotNil(matcher.match(text), text)
        }
    }

    func testLiveRunAliasesTrigger() {
        XCTAssertEqual(matcher.match("Hey Charisse! Quelle heure est-il ?")?.command, "Quelle heure est-il ?")
        XCTAssertEqual(matcher.match("Hey Jermis, j'ai besoin que ça soit à Paris.")?.command, "j'ai besoin que ça soit à Paris.")
    }

    func testBenchTranscriptionKeepsCommand() {
        XCTAssertEqual(matcher.match("Hey Javis! Quel est l'air est-il?")?.command, "Quel est l'air est-il?")
    }

    func testBenchNoiseDoesNotTrigger() {
        for text in ["Jarvis", "Jarvis, c'est le nom de l'app.", "C'est pareil, Jarvis avec le sang comptable.", "Je regardais Iron Man avec Charvis dedans.", "Peace.", "Thank you.", "Merci.", "Hey Mike!", "Marc arrive", "Hey Mac!", "Hey, Marc."] {
            XCTAssertNil(matcher.match(text), text)
        }
    }
}
