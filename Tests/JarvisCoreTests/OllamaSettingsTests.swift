import XCTest
@testable import JarvisCore

final class OllamaSettingsTests: XCTestCase {
    func testDefaultModelWhenUnset() {
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        XCTAssertEqual(OllamaSettings.model(defaults: defaults), "gpt-oss:20b")
    }

    func testConfiguredModelOverridesDefault() {
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        defaults.set("llama3.1:8b", forKey: "ollamaModel")
        XCTAssertEqual(OllamaSettings.model(defaults: defaults), "llama3.1:8b")
    }
}
