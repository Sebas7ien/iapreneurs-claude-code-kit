import XCTest
@testable import JarvisCore

final class PhononSettingsTests: XCTestCase {
    private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "test-\(UUID().uuidString)")! }

    func testEnabledByDefault() {
        XCTAssertTrue(PhononSettings.isEnabled(defaults: freshDefaults()))
    }

    func testCanBeDisabledAndReenabled() {
        let defaults = freshDefaults()
        PhononSettings.setEnabled(false, defaults: defaults)
        XCTAssertFalse(PhononSettings.isEnabled(defaults: defaults))
        PhononSettings.setEnabled(true, defaults: defaults)
        XCTAssertTrue(PhononSettings.isEnabled(defaults: defaults))
    }

    func testDefaultModelAndEnglishVoice() {
        let defaults = freshDefaults()
        XCTAssertEqual(PhononSettings.model(defaults: defaults), "phonon")
        XCTAssertEqual(PhononSettings.englishVoice(defaults: defaults), "Elodie-Rose")
    }

    func testConfiguredValuesOverrideDefaults() {
        let defaults = freshDefaults()
        defaults.set("phonon-x", forKey: PhononSettings.modelKey)
        defaults.set("Zoey", forKey: PhononSettings.englishVoiceKey)
        XCTAssertEqual(PhononSettings.model(defaults: defaults), "phonon-x")
        XCTAssertEqual(PhononSettings.englishVoice(defaults: defaults), "Zoey")
    }
}
