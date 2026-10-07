import XCTest
@testable import JarvisCore

final class AssistantErrorTests: XCTestCase {
    private let all: [AssistantError] = [.ollamaUnreachable, .micDenied, .sttFailed, .networkOffline]

    func testEveryCaseHasDistinctFrenchAndEnglishSentences() {
        for error in all {
            let fr = error.spoken(language: "fr"), en = error.spoken(language: "en")
            XCTAssertFalse(fr.isEmpty); XCTAssertFalse(en.isEmpty)
            XCTAssertNotEqual(fr, en, "\(error)")
            XCTAssertFalse(error.menuText.isEmpty)
        }
    }

    func testSentencesNameTheProblem() {
        XCTAssertTrue(AssistantError.ollamaUnreachable.spoken(language: "fr").contains("Ollama"))
        XCTAssertTrue(AssistantError.ollamaUnreachable.spoken(language: "en").contains("Ollama"))
        XCTAssertTrue(AssistantError.micDenied.spoken(language: "fr").contains("micro"))
        XCTAssertTrue(AssistantError.micDenied.spoken(language: "en").contains("microphone"))
        XCTAssertTrue(AssistantError.sttFailed.spoken(language: "fr").contains("répéter"))
        XCTAssertTrue(AssistantError.sttFailed.spoken(language: "en").contains("repeat"))
        XCTAssertTrue(AssistantError.networkOffline.spoken(language: "fr").contains("internet"))
        XCTAssertTrue(AssistantError.networkOffline.spoken(language: "en").contains("internet"))
    }

    func testUnknownLanguageSpeaksEnglish() {
        XCTAssertEqual(AssistantError.sttFailed.spoken(language: "de"), AssistantError.sttFailed.spoken(language: "en"))
    }

    func testClassifiesAnsweringFailures() {
        XCTAssertEqual(AssistantError(answering: OllamaError.unreachable), .ollamaUnreachable)
        XCTAssertEqual(AssistantError(answering: OllamaError.httpStatus(500)), .ollamaUnreachable)
        XCTAssertEqual(AssistantError(answering: OpenRouterError.offline), .networkOffline)
        XCTAssertEqual(AssistantError(answering: URLError(.notConnectedToInternet)), .networkOffline)
        XCTAssertEqual(AssistantError(answering: AssistantError.micDenied), .micDenied)
    }
}
