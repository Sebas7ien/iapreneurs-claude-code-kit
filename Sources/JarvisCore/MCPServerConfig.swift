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
}
