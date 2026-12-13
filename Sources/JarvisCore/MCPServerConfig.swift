import Foundation

/// Declarative description of one remote MCP server. Pure data: no I/O, no secrets.
public struct MCPServerConfig: Sendable, Equatable {
    /// Stable key used by `MCPPolicy` and the token store (e.g. "claraos").
    public let id: String
    /// Name spoken/shown to the user.
    public let displayName: String
    public let endpoint: URL

    public init(id: String, displayName: String, endpoint: URL) {
        self.id = id
        self.displayName = displayName
        self.endpoint = endpoint
    }
}

public extension MCPServerConfig {
    static let claraOSID = "claraos"

    /// Clara OS server. The endpoint is supplied by the user (wired by the settings layer),
    /// there is deliberately no default URL.
    static func claraOS(endpoint: URL) -> MCPServerConfig {
        MCPServerConfig(id: claraOSID, displayName: "Clara OS", endpoint: endpoint)
    }

    static let gmailID = "gmail"
    static let gmailDefaultEndpoint = URL(string: "http://127.0.0.1:8811/mcp")!

    /// Local Gmail MCP server (no OAuth on the Jarvis side). Loopback only: returns nil for any
    /// non-loopback host so mail content can never be routed to a remote endpoint.
    static func gmail(endpoint: URL = gmailDefaultEndpoint) -> MCPServerConfig? {
        guard let scheme = endpoint.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = endpoint.host?.lowercased(),
              ["127.0.0.1", "localhost", "::1"].contains(host)
        else { return nil }
        return MCPServerConfig(id: gmailID, displayName: "Gmail", endpoint: endpoint)
    }
}
