import XCTest
@testable import JarvisCore

final class FollowUpWindowTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)

    func testClosedByDefault() {
        XCTAssertFalse(FollowUpWindow().isOpen(at: start))
    }

    func testOpenUntilDuration() {
        var window = FollowUpWindow(duration: 60)
        window.open(at: start)
        XCTAssertTrue(window.isOpen(at: start.addingTimeInterval(59)))
        XCTAssertFalse(window.isOpen(at: start.addingTimeInterval(60)))
    }

    func testReopeningRestartsTheWindow() {
        var window = FollowUpWindow(duration: 60)
        window.open(at: start)
        window.open(at: start.addingTimeInterval(50))
        XCTAssertTrue(window.isOpen(at: start.addingTimeInterval(100)))
    }

    func testCloseEndsTheWindow() {
        var window = FollowUpWindow()
        window.open(at: start)
        window.close()
        XCTAssertFalse(window.isOpen(at: start))
    }
}
