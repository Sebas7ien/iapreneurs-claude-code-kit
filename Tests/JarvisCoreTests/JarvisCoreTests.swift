import XCTest
@testable import JarvisCore

final class JarvisCoreTests: XCTestCase {
    func testNameIsJarvis() {
        XCTAssertEqual(JarvisCore.name, "Jarvis")
    }
}
