import XCTest
@testable import JarvisCore

final class WakeRouterTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)

    private func routerWithOpenWindow() -> WakeRouter {
        var router = WakeRouter()
        router.turnSucceeded(at: start)
        return router
    }

    func testClosedWindowIgnoresPhraseWithoutWakeWord() {
        var router = WakeRouter()
        XCTAssertEqual(router.route("quelle heure est-il ?", at: start), .ignore)
    }

    func testClosedWindowStillAcceptsWakeWord() {
        var router = WakeRouter()
        XCTAssertEqual(router.route("Hey Jarvis, ouvre Safari", at: start), .command("ouvre Safari"))
    }

    func testOpenWindowAcceptsPhraseWithoutWakeWord() {
        var router = routerWithOpenWindow()
        XCTAssertEqual(router.route("et demain ?", at: start.addingTimeInterval(10)), .command("et demain ?"))
    }

    func testOpenWindowAcceptsWakeWordCommand() {
        var router = routerWithOpenWindow()
        XCTAssertEqual(router.route("Hey Jarvis, ouvre Safari", at: start.addingTimeInterval(10)), .command("ouvre Safari"))
    }

    func testWindowOpenAt59sClosedAt60s() {
        var router = routerWithOpenWindow()
        XCTAssertEqual(router.route("merci", at: start.addingTimeInterval(59)), .command("merci"))
        var other = routerWithOpenWindow()
        XCTAssertEqual(other.route("merci", at: start.addingTimeInterval(60)), .ignore)
    }

    func testSuccessfulTurnRestartsTheWindow() {
        var router = routerWithOpenWindow()
        router.turnSucceeded(at: start.addingTimeInterval(50))
        XCTAssertEqual(router.route("encore", at: start.addingTimeInterval(100)), .command("encore"))
    }

    func testWakeWordAloneAwaitsNextUtterance() {
        var router = WakeRouter()
        XCTAssertEqual(router.route("Hey Jarvis", at: start), .awaitCommand)
        XCTAssertEqual(router.route("quelle heure est-il ?", at: start.addingTimeInterval(5)), .command("quelle heure est-il ?"))
        XCTAssertEqual(router.route("autre chose", at: start.addingTimeInterval(6)), .ignore)
    }

    func testEmptyOrPunctuationOnlyIsIgnoredInsideWindow() {
        var router = routerWithOpenWindow()
        for noise in ["", "   ", "...", " . ", "?!", "…"] {
            XCTAssertEqual(router.route(noise, at: start.addingTimeInterval(5)), .ignore, "[\(noise)]")
        }
    }
}
