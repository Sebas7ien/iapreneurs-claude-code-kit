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

    // MARK: - Gmail

    func testGmailReadToolsAllowedWithoutConfirmation() throws {
        for tool in ["gmail_search", "gmail_get_message", "gmail_get_thread"] {
            try MCPPolicy.authorize(tool: tool, server: "gmail")
            XCTAssertFalse(MCPPolicy.requiresConfirmation(tool: tool, server: "gmail"), tool)
        }
    }

    func testGmailDraftRequiresConfirmation() throws {
        try MCPPolicy.authorize(tool: "gmail_create_draft", server: "gmail")
        XCTAssertTrue(MCPPolicy.requiresConfirmation(tool: "gmail_create_draft", server: "gmail"))
        XCTAssertTrue(MCPPolicy.requiresConfirmation("gmail_create_draft"))
        // Clara behaviour unchanged, and confirmation is per server.
        XCTAssertTrue(MCPPolicy.requiresConfirmation(tool: "create_draft", server: "claraos"))
        XCTAssertFalse(MCPPolicy.requiresConfirmation(tool: "ask_clara", server: "claraos"))
        XCTAssertFalse(MCPPolicy.requiresConfirmation(tool: "create_draft", server: "gmail"))
    }

    func testGmailSendLikeAndUpdateToolsRejected() {
        let names = ["gmail_send_message", "gmail_send_draft", "send_email", "gmail_reply", "gmail_forward",
                     "gmail_update_draft", "update_draft", "gmail_delete_message", "gmail_trash_message",
                     "gmail_trash_thread", "gmail_modify_labels", "gmail_list_labels"]
        for name in names {
            XCTAssertThrowsError(try MCPPolicy.authorize(tool: name, server: "gmail"), name)
            XCTAssertTrue(MCPPolicy.exposed(names: [name], server: "gmail").isEmpty, name)
        }
        XCTAssertTrue(MCPPolicy.allowedTools(for: "gmail").allSatisfy { !MCPPolicy.isSendLike($0) && !MCPPolicy.isMutationLike($0) })
    }

    func testGmailUnknownToolNotExposed() {
        let listed = ["gmail_search", "gmail_brand_new_tool", "gmail_create_draft", "gmail_modify_labels"]
        XCTAssertEqual(MCPPolicy.exposed(names: listed, server: "gmail"), ["gmail_search", "gmail_create_draft"])
        // Clara tools are not allowed on Gmail and vice versa.
        XCTAssertTrue(MCPPolicy.exposed(names: ["ask_clara"], server: "gmail").isEmpty)
        XCTAssertTrue(MCPPolicy.exposed(names: ["gmail_search"], server: "claraos").isEmpty)
    }

    func testGmailConfigLoopbackOnly() {
        let config = MCPServerConfig.gmail()
        XCTAssertEqual(config?.id, "gmail")
        XCTAssertEqual(config?.endpoint.absoluteString, "http://127.0.0.1:8811/mcp")
        XCTAssertNotNil(MCPServerConfig.gmail(endpoint: URL(string: "http://localhost:9000/mcp")!))
        XCTAssertNotNil(MCPServerConfig.gmail(endpoint: URL(string: "http://[::1]:9000/mcp")!))
        XCTAssertNil(MCPServerConfig.gmail(endpoint: URL(string: "https://example.com/mcp")!))
        XCTAssertNil(MCPServerConfig.gmail(endpoint: URL(string: "http://127.0.0.1.evil.com/mcp")!))
    }
}
