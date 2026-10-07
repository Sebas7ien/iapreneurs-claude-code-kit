import XCTest
@testable import JarvisCore

final class LanguageResolverTests: XCTestCase {
    func testConfidentFrench() {
        var resolver = LanguageResolver()
        XCTAssertEqual(resolver.resolve(language: "fr", confidence: 0.9), "fr")
    }

    /// Regression: Whisper reports only the detected language, so English must not be lost.
    func testConfidentEnglishAfterFrench() {
        var resolver = LanguageResolver()
        _ = resolver.resolve(language: "fr", confidence: 0.99)
        XCTAssertEqual(resolver.resolve(language: "en", confidence: 0.97), "en")
    }

    func testLowConfidenceFallsBackToPreviousLanguage() {
        var resolver = LanguageResolver()
        _ = resolver.resolve(language: "en", confidence: 0.9)
        XCTAssertEqual(resolver.resolve(language: "fr", confidence: 0.4), "en")
    }

    func testLowConfidenceWithoutHistoryKeepsDetectedLanguage() {
        var resolver = LanguageResolver()
        XCTAssertEqual(resolver.resolve(language: "en", confidence: 0.4), "en")
    }

    func testUnsupportedLanguageFallsBackToPrevious() {
        var resolver = LanguageResolver()
        _ = resolver.resolve(language: "en", confidence: 0.9)
        XCTAssertEqual(resolver.resolve(language: "de", confidence: 0.95), "en")
    }

    func testUnsupportedLanguageWithoutHistoryDefaultsToFrench() {
        var resolver = LanguageResolver()
        XCTAssertEqual(resolver.resolve(language: "de", confidence: 0.95), "fr")
    }
}
