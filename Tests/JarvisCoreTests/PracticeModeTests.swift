import XCTest
@testable import JarvisCore

final class PracticeModeTests: XCTestCase {
    func testStartPhrases() {
        let phrases = [
            "Let's practice English.",
            "lets practice english",
            "Let's practise English!",
            "I want to practice my English",
            "Can we practice English together?",
            "English practice please",
            "Let us practice English",
            "Start practice mode",
            "Pratiquons l'anglais",
            "Je veux m'entraîner en anglais",
            "Entraîne-moi en anglais",
            "On pratique l'anglais ?",
            "Active le mode apprentissage",
            "Je veux apprendre l'anglais",
        ]
        for phrase in phrases {
            XCTAssertEqual(PracticeCommand.detect(phrase), .start, phrase)
        }
    }

    func testStopPhrases() {
        let phrases = [
            "Stop practice.",
            "Stop, practice.",
            "stop practicing",
            "Stop practising English",
            "Stop the practice",
            "End practice mode",
            "Quit the practice",
            "Arrête l'entraînement",
            "Arrête le mode apprentissage",
            "Quitte le mode apprentissage",
            "Fin de l'entraînement",
        ]
        for phrase in phrases {
            XCTAssertEqual(PracticeCommand.detect(phrase), .stop, phrase)
        }
    }

    func testStopWinsOverStartKeywords() {
        XCTAssertEqual(PracticeCommand.detect("stop practicing English"), .stop)
    }

    func testOrdinarySentencesAreIgnored() {
        let phrases = [
            "Quelle heure est-il ?",
            "What's the weather in Paris?",
            "Open Notes",
            "Traduis bonjour en anglais",
            "How do you say practice in French?",
            "Arrête la musique",
            "Stop the music",
            "I speak English every day",
        ]
        for phrase in phrases {
            XCTAssertNil(PracticeCommand.detect(phrase), phrase)
        }
    }

    func testAnnouncementsExistInBothLanguages() {
        for intent in [PracticeIntent.start, .stop] {
            let fr = PracticeCommand.announcement(for: intent, language: "fr")
            let en = PracticeCommand.announcement(for: intent, language: "en")
            XCTAssertFalse(fr.isEmpty)
            XCTAssertFalse(en.isEmpty)
            XCTAssertNotEqual(fr, en)
        }
    }

    func testPromptMentionsLevelAndSingleCorrection() {
        for level in EnglishLevel.allCases {
            let prompt = PracticePrompt.system(level: level)
            XCTAssertTrue(prompt.contains("CEFR \(level.rawValue)"))
            XCTAssertTrue(prompt.contains("Always reply in English"))
            XCTAssertTrue(prompt.contains("exactly one short correction"))
            XCTAssertTrue(prompt.contains("Small tip"))
        }
        XCTAssertNotEqual(PracticePrompt.system(level: .a2), PracticePrompt.system(level: .b2))
    }
}
