import XCTest
@testable import JarvisCore

final class PracticeSettingsTests: XCTestCase {
    private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "test-\(UUID().uuidString)")! }

    func testDefaultLevelWhenUnset() {
        XCTAssertEqual(PracticeSettings.level(defaults: freshDefaults()), .b1)
    }

    func testLevelIsReadBackFromDefaults() {
        let defaults = freshDefaults()
        for level in EnglishLevel.allCases {
            defaults.set(level.rawValue, forKey: PracticeSettings.levelKey)
            XCTAssertEqual(PracticeSettings.level(defaults: defaults), level)
        }
    }

    func testInvalidLevelFallsBackToDefault() {
        let defaults = freshDefaults()
        defaults.set("C2", forKey: PracticeSettings.levelKey)
        XCTAssertEqual(PracticeSettings.level(defaults: defaults), .b1)
    }

    func testVoicesAreStoredPerLanguage() {
        let defaults = freshDefaults()
        XCTAssertNil(PracticeSettings.voiceIdentifier(language: "en", defaults: defaults))
        defaults.set("voice.fr.x", forKey: PracticeSettings.voiceKey(language: "fr"))
        defaults.set("voice.en.y", forKey: PracticeSettings.voiceKey(language: "en"))
        XCTAssertEqual(PracticeSettings.voiceIdentifier(language: "fr", defaults: defaults), "voice.fr.x")
        XCTAssertEqual(PracticeSettings.voiceIdentifier(language: "en", defaults: defaults), "voice.en.y")
    }

    func testFrenchDefaultsToAurelieUntilChosen() {
        XCTAssertEqual(PracticeSettings.voiceIdentifier(language: "fr", defaults: freshDefaults()),
                       "com.apple.voice.enhanced.fr-FR.Aurelie")
    }

    func testEmptyVoiceMeansAutomatic() {
        let defaults = freshDefaults()
        defaults.set("", forKey: PracticeSettings.voiceKey(language: "fr"))
        XCTAssertNil(PracticeSettings.voiceIdentifier(language: "fr", defaults: defaults))
    }
}
