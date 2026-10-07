import XCTest
@testable import JarvisCore

final class SentenceChunkerTests: XCTestCase {
    func testEmitsSentenceOnceFollowedBySpace() {
        var chunker = SentenceChunker()
        XCTAssertEqual(chunker.feed("Bonjour"), [])
        XCTAssertEqual(chunker.feed(" à tous."), [])      // end punctuation, next char unknown yet
        XCTAssertEqual(chunker.feed(" Comment"), ["Bonjour à tous."])
        XCTAssertEqual(chunker.flush(), "Comment")
    }

    func testDoesNotSplitDecimals() {
        var chunker = SentenceChunker()
        XCTAssertEqual(chunker.feed("Il fait 3.5 degrés. Voilà"), ["Il fait 3.5 degrés."])
    }

    func testMultipleSentencesInOneFragment() {
        var chunker = SentenceChunker()
        XCTAssertEqual(chunker.feed("Oui ! Non ? Peut-être. Fin"), ["Oui !", "Non ?", "Peut-être."])
    }

    func testFlushReturnsTrailingSentence() {
        var chunker = SentenceChunker()
        _ = chunker.feed("Canberra.")
        XCTAssertEqual(chunker.flush(), "Canberra.")
        XCTAssertNil(chunker.flush())
    }

    func testNewlineEndsSentence() {
        var chunker = SentenceChunker()
        XCTAssertEqual(chunker.feed("Un\nDeux"), ["Un"])
    }
}
