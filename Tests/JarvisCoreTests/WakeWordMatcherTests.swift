import XCTest
@testable import JarvisCore

final class WakeWordMatcherTests: XCTestCase {
    private let matcher = WakeWordMatcher()

    func testExactWakeWordWithCommand() {
        XCTAssertEqual(matcher.match("Jarvis, quelle heure est-il ?")?.command, "quelle heure est-il ?")
    }

    func testToleratesWhisperVariants() {
        for variant in ["Jarvice, ouvre Safari", "jarvis ouvre Safari", "Jarvès, ouvre Safari",
                        "Gervais, ouvre Safari", "Djarvis, ouvre Safari", "Jarvi's, ouvre Safari",
                        "Chervis, ouvre Safari", "Charvis, ouvre Safari", "Gervis, ouvre Safari"] {
            XCTAssertEqual(matcher.match(variant)?.command, "ouvre Safari", variant)
        }
    }

    func testWakeWordAfterGreeting() {
        XCTAssertEqual(matcher.match("Hey Jarvis, what time is it?")?.command, "what time is it?")
    }

    func testWakeWordAloneGivesEmptyCommand() {
        XCTAssertEqual(matcher.match("Jarvis.")?.command, "")
    }

    func testNoWakeWord() {
        for text in ["", "Quelle heure est-il ?", "Thank you.", "Le service est ouvert", "Harvest time is near", "Merci beaucoup", "Service, merci", "Mervin arrive"] {
            XCTAssertNil(matcher.match(text), text)
        }
    }

    func testWakeWordTooLateInSentenceIsIgnored() {
        XCTAssertNil(matcher.match("Je pensais que ce film parlait de Jarvis"))
    }
}
