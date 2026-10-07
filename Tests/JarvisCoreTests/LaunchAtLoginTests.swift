import XCTest
@testable import JarvisCore

private final class FakeLoginItem: LoginItemService, @unchecked Sendable {
    var isEnabled: Bool
    var failure: Error?
    var calls: [String] = []

    init(enabled: Bool) { isEnabled = enabled }

    func register() throws {
        calls.append("register")
        if let failure { throw failure }
        isEnabled = true
    }

    func unregister() throws {
        calls.append("unregister")
        if let failure { throw failure }
        isEnabled = false
    }
}

final class LaunchAtLoginTests: XCTestCase {
    func testToggleRegistersWhenDisabled() throws {
        let service = FakeLoginItem(enabled: false)
        XCTAssertTrue(try LaunchAtLogin(service: service).toggle())
        XCTAssertEqual(service.calls, ["register"])
    }

    func testToggleUnregistersWhenEnabled() throws {
        let service = FakeLoginItem(enabled: true)
        XCTAssertFalse(try LaunchAtLogin(service: service).toggle())
        XCTAssertEqual(service.calls, ["unregister"])
    }

    func testStateReflectsServiceNotLocalFlag() {
        let service = FakeLoginItem(enabled: false)
        let login = LaunchAtLogin(service: service)
        service.isEnabled = true
        XCTAssertTrue(login.isEnabled)
    }

    func testFailureIsThrownAndStateUnchanged() {
        let service = FakeLoginItem(enabled: false)
        service.failure = NSError(domain: "test", code: 1)
        let login = LaunchAtLogin(service: service)
        XCTAssertThrowsError(try login.toggle())
        XCTAssertFalse(login.isEnabled)
    }
}
