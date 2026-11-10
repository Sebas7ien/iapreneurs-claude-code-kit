import XCTest
@testable import JarvisCore

final class MCPPolicyTests: XCTestCase {
    /// Mirrors how a client must gate a network call: authorize first, then perform.
    private func guardedCall(tool: String, server: String, network: () -> Void) throws {
        try MCPPolicy.authorize(tool: tool, server: server)
        network()
    }

    func testCallNonAllowlistedToolThrowsWithoutNetwork() {
        var networkCalls = 0
        XCTAssertThrowsError(
            try guardedCall(tool: "delete_calendar_event", server: "claraos") { networkCalls += 1 }
        ) { XCTAssertTrue($0 is MCPPolicyError) }
        XCTAssertThrowsError(
            try guardedCall(tool: "ask_clara", server: "unknown-server") { networkCalls += 1 }
        )
        XCTAssertEqual(networkCalls, 0)
    }

    func testAllowlistedToolPasses() throws {
        var networkCalls = 0
        for tool in MCPPolicy.allowedTools(for: "claraos") {
            try guardedCall(tool: tool, server: "claraos") { networkCalls += 1 }
        }
        XCTAssertEqual(networkCalls, 6)
    }

    func testSendToolsAlwaysRejected() {
        let names = ["send_invoice", "sms_send", "whatsapp_send", "telegram_send_message",
                     "send_message", "SEND_EMAIL", "gmail_reply", "forward"]
        for name in names {
            XCTAssertThrowsError(try MCPPolicy.authorize(tool: name, server: "claraos"), name)
            XCTAssertTrue(MCPPolicy.exposed(names: [name], server: "claraos").isEmpty, name)
        }
        // No allowlisted tool may itself be send-like.
        XCTAssertTrue(MCPPolicy.allowedTools(for: "claraos").allSatisfy { !MCPPolicy.isSendLike($0) })
    }

    func testUnlistedToolNotExposed() {
        let listed = ["ask_clara", "send_invoice", "create_calendar_event", "tasks_list", "sms_send"]
        XCTAssertEqual(MCPPolicy.exposed(names: listed, server: "claraos"), ["ask_clara", "tasks_list"])
        XCTAssertTrue(MCPPolicy.exposed(names: listed, server: "other").isEmpty)
    }

    func testConfirmationOnlyForCreateDraft() {
        XCTAssertTrue(MCPPolicy.requiresConfirmation("create_draft"))
        XCTAssertFalse(MCPPolicy.requiresConfirmation("ask_clara"))
    }

    func testClaraConfigUsesSuppliedEndpoint() {
        let url = URL(string: "https://example.test/mcp")!
        let config = MCPServerConfig.claraOS(endpoint: url)
        XCTAssertEqual(config.id, "claraos")
        XCTAssertEqual(config.endpoint, url)
    }
}
