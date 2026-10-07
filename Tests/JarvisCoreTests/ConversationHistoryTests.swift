import XCTest
@testable import JarvisCore

final class ConversationHistoryTests: XCTestCase {
    private final class Clock: @unchecked Sendable {
        var date = Date(timeIntervalSince1970: 1_000)
    }

    func testEmptyAtStart() {
        var history = ConversationHistory()
        XCTAssertTrue(history.messages().isEmpty)
    }

    func testRecordsUserThenAssistantInOrder() {
        var history = ConversationHistory()
        history.record(user: "a", assistant: "b")
        history.record(user: "c", assistant: "d")
        XCTAssertEqual(history.messages().map(\.content), ["a", "b", "c", "d"])
        XCTAssertEqual(history.messages().map(\.role), ["user", "assistant", "user", "assistant"])
    }

    func testKeepsOnlyTheLastTenTurns() {
        var history = ConversationHistory()
        for i in 1...12 { history.record(user: "u\(i)", assistant: "a\(i)") }
        let messages = history.messages()
        XCTAssertEqual(messages.count, 20)
        XCTAssertEqual(messages.first?.content, "u3")
        XCTAssertEqual(messages.last?.content, "a12")
    }

    func testExpiresAfterFiveMinutesOfInactivity() {
        let clock = Clock()
        var history = ConversationHistory(now: { clock.date })
        history.record(user: "a", assistant: "b")
        clock.date += 5 * 60 - 1
        XCTAssertEqual(history.messages().count, 2)
        clock.date += 2
        XCTAssertTrue(history.messages().isEmpty)
    }

    func testActivityExtendsTheWindow() {
        let clock = Clock()
        var history = ConversationHistory(now: { clock.date })
        history.record(user: "a", assistant: "b")
        clock.date += 4 * 60
        history.record(user: "c", assistant: "d")
        clock.date += 4 * 60
        XCTAssertEqual(history.messages().count, 4)
    }

    func testStaleTurnsAreNotKeptWhenRecordingAfterExpiry() {
        let clock = Clock()
        var history = ConversationHistory(now: { clock.date })
        history.record(user: "old", assistant: "old")
        clock.date += 10 * 60
        history.record(user: "new", assistant: "new")
        XCTAssertEqual(history.messages().map(\.content), ["new", "new"])
    }

    func testClearEmptiesHistory() {
        var history = ConversationHistory()
        history.record(user: "a", assistant: "b")
        history.clear()
        XCTAssertTrue(history.messages().isEmpty)
    }
}
