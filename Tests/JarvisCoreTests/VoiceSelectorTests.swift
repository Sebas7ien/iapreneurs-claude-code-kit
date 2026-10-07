import XCTest
@testable import JarvisCore

final class VoiceSelectorTests: XCTestCase {
    private let voices = [
        VoiceCandidate(identifier: "com.apple.voice.compact.fr-CA.Amelie", language: "fr-CA", quality: 1),
        VoiceCandidate(identifier: "com.apple.voice.compact.fr-FR.Thomas", language: "fr-FR", quality: 1),
        VoiceCandidate(identifier: "com.apple.voice.enhanced.fr-FR.Audrey", language: "fr-FR", quality: 2),
        VoiceCandidate(identifier: "com.apple.voice.compact.en-US.Samantha", language: "en-US", quality: 1),
        VoiceCandidate(identifier: "com.apple.voice.compact.en-GB.Daniel", language: "en-GB", quality: 1),
        VoiceCandidate(identifier: "com.apple.voice.compact.en-AU.Karen", language: "en-AU", quality: 1),
        VoiceCandidate(identifier: "com.apple.speech.synthesis.voice.Zarvox", language: "en-US", quality: 3),
    ]

    func testPrefersHigherQuality() {
        XCTAssertEqual(VoiceSelector.select(language: "fr", from: voices)?.identifier,
                       "com.apple.voice.enhanced.fr-FR.Audrey")
    }

    func testPrefersPreferredRegionAtEqualQuality() {
        XCTAssertEqual(VoiceSelector.select(language: "en", from: voices)?.identifier,
                       "com.apple.voice.compact.en-US.Samantha")
    }

    func testNoveltyVoicesAreExcludedEvenIfHighQuality() {
        let only = [voices.last!]
        XCTAssertNil(VoiceSelector.select(language: "en", from: only))
    }

    func testNilWhenNoVoiceForLanguage() {
        XCTAssertNil(VoiceSelector.select(language: "de", from: voices))
    }

    func testFallsBackToOtherRegion() {
        let only = [voices[0]]
        XCTAssertEqual(VoiceSelector.select(language: "fr", from: only)?.identifier,
                       "com.apple.voice.compact.fr-CA.Amelie")
    }

    func testPreferredVoiceWinsWhenItMatchesTheLanguage() {
        XCTAssertEqual(
            VoiceSelector.select(language: "en", from: voices, preferred: "com.apple.voice.compact.en-GB.Daniel")?.identifier,
            "com.apple.voice.compact.en-GB.Daniel")
    }

    func testPreferredVoiceOfAnotherLanguageOrUnknownIsIgnored() {
        XCTAssertEqual(
            VoiceSelector.select(language: "en", from: voices, preferred: "com.apple.voice.enhanced.fr-FR.Audrey")?.identifier,
            "com.apple.voice.compact.en-US.Samantha")
        XCTAssertEqual(
            VoiceSelector.select(language: "fr", from: voices, preferred: "gone")?.identifier,
            "com.apple.voice.enhanced.fr-FR.Audrey")
    }

    func testCandidatesAreRankedAndExcludeNovelty() {
        let ids = VoiceSelector.candidates(language: "en", from: voices).map(\.identifier)
        XCTAssertEqual(ids.first, "com.apple.voice.compact.en-US.Samantha")
        XCTAssertEqual(ids.count, 3)
    }
}
