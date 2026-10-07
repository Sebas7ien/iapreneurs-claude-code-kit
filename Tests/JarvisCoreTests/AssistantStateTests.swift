import XCTest
@testable import JarvisCore

final class AssistantStateTests: XCTestCase {
    func testHappyPathCycle() {
        var machine = AssistantStateMachine()
        XCTAssertEqual(machine.state, .idle)
        XCTAssertTrue(machine.transition(to: .listening))
        XCTAssertTrue(machine.transition(to: .thinking))
        XCTAssertTrue(machine.transition(to: .speaking))
        XCTAssertTrue(machine.transition(to: .idle))
    }

    func testInvalidTransitionIsRejectedAndStateKept() {
        var machine = AssistantStateMachine()
        XCTAssertFalse(machine.transition(to: .speaking))
        XCTAssertEqual(machine.state, .idle)
        machine.transition(to: .listening)
        XCTAssertFalse(machine.transition(to: .speaking))
        XCTAssertEqual(machine.state, .listening)
    }

    func testAbortToIdleFromActiveStates() {
        for state in [AssistantState.listening, .thinking, .speaking] {
            XCTAssertTrue(state.canTransition(to: .idle), "\(state) should abort to idle")
        }
    }

    func testNoSelfTransition() {
        for state in AssistantState.allCases {
            XCTAssertFalse(state.canTransition(to: state))
        }
    }
}
