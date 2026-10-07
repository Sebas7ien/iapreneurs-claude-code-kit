import XCTest
@testable import JarvisCore

final class EnergyVADTests: XCTestCase {
    private func tone(seconds: Double, amplitude: Float = 0.2) -> [Float] {
        (0..<Int(seconds * 16_000)).map { amplitude * sin(2 * .pi * 220 * Float($0) / 16_000) }
    }

    private func silence(seconds: Double, amplitude: Float = 0) -> [Float] {
        (0..<Int(seconds * 16_000)).map { _ in amplitude * Float.random(in: -1...1) }
    }

    func testSilenceProducesNothing() {
        var vad = EnergyVAD()
        XCTAssertTrue(vad.process(silence(seconds: 30)).isEmpty)
    }

    func testRoomNoiseBelowThresholdProducesNothing() {
        var vad = EnergyVAD()
        XCTAssertTrue(vad.process(silence(seconds: 30, amplitude: 0.01)).isEmpty)  // rms ≈ 0.006
    }

    func testSpeechBetweenSilencesIsEmittedOnce() {
        var vad = EnergyVAD()
        let audio = silence(seconds: 1) + tone(seconds: 2) + silence(seconds: 2)
        let utterances = vad.process(audio)
        XCTAssertEqual(utterances.count, 1)
        let seconds = Double(utterances[0].count) / 16_000
        XCTAssertGreaterThan(seconds, 2.0)
        XCTAssertLessThan(seconds, 3.8)
    }

    func testShortBurstIsIgnored() {
        var vad = EnergyVAD()
        XCTAssertTrue(vad.process(silence(seconds: 1) + tone(seconds: 0.12) + silence(seconds: 2)).isEmpty)
    }

    func testWorksWhenFedInSmallChunks() {
        var vad = EnergyVAD()
        let audio = silence(seconds: 1) + tone(seconds: 1.5) + silence(seconds: 2)
        var utterances: [[Float]] = []
        var index = 0
        while index < audio.count {
            let end = min(index + 1000, audio.count)
            utterances += vad.process(Array(audio[index..<end]))
            index = end
        }
        XCTAssertEqual(utterances.count, 1)
    }

    func testTwoUtterancesSeparatedByPause() {
        var vad = EnergyVAD()
        let audio = tone(seconds: 1) + silence(seconds: 1.5) + tone(seconds: 1) + silence(seconds: 1.5)
        XCTAssertEqual(vad.process(audio).count, 2)
    }

    /// Regression: keyboard typing (short broadband clicks, a few per second) must not open utterances.
    func testKeyboardTypingProducesNothing() {
        var generator = SystemRandomNumberGenerator()
        var audio = silence(seconds: 1)
        for _ in 0..<80 {
            let click = (0..<Int(0.04 * 16_000)).map { _ in Float.random(in: -0.4...0.4, using: &generator) }
            audio += click + silence(seconds: Double.random(in: 0.08...0.45, using: &generator), amplitude: 0.004)
        }
        audio += silence(seconds: 2)
        var vad = EnergyVAD()
        XCTAssertTrue(vad.process(audio).isEmpty)
    }

    func testSpeechStillDetectedAmongKeystrokes() {
        let click = (0..<640).map { _ in Float.random(in: -0.4...0.4) }
        var vad = EnergyVAD()
        let audio = silence(seconds: 1) + click + silence(seconds: 0.3) + tone(seconds: 1.5) + silence(seconds: 2)
        XCTAssertEqual(vad.process(audio).count, 1)
    }
}
