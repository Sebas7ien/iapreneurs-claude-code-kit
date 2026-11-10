import Foundation

public struct MCPPolicyError: Error, LocalizedError, Equatable {
    public let message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Security policy for MCP tool calls. Everything here is a code constant: the allowlist is
/// never read from user defaults, files, or the environment, so a tampered server or config
/// cannot widen what Jarvis is able to call.
public enum MCPPolicy {
    // Clara OS tool names were read from claraos-projects/claraos-api/mcp_server.py
    // (`@_tool` functions). Only read-only tools useful by voice are listed; every write or
    // outbound tool (send_invoice, sms_send, whatsapp_send, telegram_send_message, create_*,
    // update_*, delete_*, connect_*, reply_*, *_append_*, sheets_write...) is deliberately absent.
    private static let allowlists: [String: Set<String>] = [
        MCPServerConfig.claraOSID: [
            "ask_clara",
            "list_invoices",
            "get_invoice",
            "list_calendar_events",
            "tasks_list",
            "contacts_search",
        ],
    ]

    /// Tools that must be confirmed by voice before the network call.
    private static let confirmationRequired: Set<String> = ["create_draft"]

    /// Substrings that mark an outbound/sending tool. Rejected even if allowlisted.
    private static let sendMarkers = ["send", "reply", "forward"]

    public static func allowedTools(for serverID: String) -> Set<String> {
        allowlists[serverID] ?? []
    }

    public static func requiresConfirmation(_ tool: String) -> Bool {
        confirmationRequired.contains(tool)
    }

    /// Pure check (no I/O). Throws unless `tool` is allowlisted for `server` and is not send-like.
    public static func authorize(tool: String, server: String) throws {
        if isSendLike(tool) {
            throw MCPPolicyError(message: "Sending messages is not allowed.")
        }
        guard allowedTools(for: server).contains(tool) else {
            throw MCPPolicyError(message: "That action is not allowed on this server.")
        }
    }

    /// Names from a `tools/list` result that are allowlisted for `server` (server order kept).
    public static func exposed(names: [String], server: String) -> [String] {
        names.filter { (try? authorize(tool: $0, server: server)) != nil }
    }

    static func isSendLike(_ tool: String) -> Bool {
        let lowered = tool.lowercased()
        return sendMarkers.contains { lowered.contains($0) }
    }
}
