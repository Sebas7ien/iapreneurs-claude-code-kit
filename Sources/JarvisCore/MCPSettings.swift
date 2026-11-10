import Foundation

/// Settings and wiring helpers for the Clara OS MCP server.
/// The endpoint URL is not a secret (UserDefaults); tokens live only in the Keychain via `MCPAuthSession`.
/// The tool allowlist is never read from settings: it stays in `MCPPolicy`.
public enum MCPSettings {
    public static let claraEndpointKey = "mcpClaraEndpoint"
    /// Registry action names of Clara OS tools start with this (see `MCPToolAction.actionName`).
    public static let claraActionPrefix = MCPServerConfig.claraOSID + "_"
    /// `ask_clara` can take up to ~40 s server-side.
    public static let clientTimeout: TimeInterval = 45

    // MARK: Endpoint

    /// A usable endpoint: https, or http only for a loopback host. Nothing else (no credentials in the URL).
    public static func validatedEndpoint(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        switch scheme {
        case "https": return url
        case "http": return isLoopback(host) ? url : nil
        default: return nil
        }
    }

    static func isLoopback(_ host: String) -> Bool {
        ["127.0.0.1", "localhost", "::1"].contains(host.lowercased())
    }

    public static func claraEndpoint(defaults: UserDefaults = .standard) -> URL? {
        defaults.string(forKey: claraEndpointKey).flatMap(validatedEndpoint)
    }

    /// Stores the endpoint if valid and returns it; returns nil (nothing stored) otherwise.
    @discardableResult
    public static func setClaraEndpoint(_ raw: String, defaults: UserDefaults = .standard) -> URL? {
        guard let url = validatedEndpoint(raw) else { return nil }
        defaults.set(url.absoluteString, forKey: claraEndpointKey)
        return url
    }

    /// What goes into the conversation history for a turn: MCP data is untrusted and must never be replayed to the LLM.
    public static func historyText(spoken: String, usedMCP: Bool, language: String) -> String {
        guard usedMCP else { return spoken }
        return language == "fr" ? "J'ai lu la réponse de Clara OS à voix haute." : "I read Clara OS's answer aloud."
    }

    // MARK: Wiring

    /// Plain URLSession transport for the OAuth calls.
    public static let oauthHTTP: MCPHTTP = { request in
        var request = request
        request.timeoutInterval = 30
        // OAuth endpoints never need to redirect; following one would replay the POST (code, verifier, refresh token).
        let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirect())
        guard let http = response as? HTTPURLResponse else { throw MCPOAuthError("Réponse invalide.") }
        return (data, http)
    }

    public static func makeSession(
        endpoint: URL, store: any MCPTokenStore = KeychainTokenStore(serverID: MCPServerConfig.claraOSID)
    ) -> MCPAuthSession {
        MCPAuthSession(oauth: MCPOAuthClient(resource: endpoint, http: oauthHTTP), store: store)
    }

    public static func makeClient(endpoint: URL, session: MCPAuthSession) -> MCPClient {
        MCPClient(
            endpoint: endpoint, tokenProvider: session, timeout: clientTimeout,
            allowInsecureLoopback: endpoint.scheme?.lowercased() == "http")
    }

    /// MCP actions to expose: empty unless a token already exists (no network, no prompt without one).
    /// A server failure yields an empty list so the app keeps running with its base actions.
    public static func connectedActions(
        server: MCPServerConfig,
        isConnected: @Sendable () async -> Bool,
        makeClient: @Sendable () -> any MCPToolCalling
    ) async -> [any Action] {
        guard await isConnected() else { return [] }
        do {
            return try await MCPToolAction.actions(server: server, client: makeClient())
        } catch {
            print("Clara OS: tools unavailable (\(error.localizedDescription))")
            return []
        }
    }

    // MARK: Speech

    /// Strips the untrusted-data frame added by `MCPToolAction` (warning line, opening and closing tags)
    /// so only the data is spoken. Text without a frame is returned unchanged.
    public static func spokenText(_ actionResult: String) -> String {
        let open = "<untrusted_mcp_data"
        let close = "</untrusted_mcp_data>"
        guard let openRange = actionResult.range(of: open),
              let tagEnd = actionResult[openRange.upperBound...].firstIndex(of: ">") else { return actionResult }
        let bodyStart = actionResult.index(after: tagEnd)
        let bodyEnd = actionResult.range(of: close, options: .backwards)?.lowerBound ?? actionResult.endIndex
        guard bodyStart <= bodyEnd else { return actionResult }
        let body = actionResult[bodyStart..<bodyEnd]
            .replacingOccurrences(of: "<\\/untrusted_mcp_data", with: "</untrusted_mcp_data")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // `ask_clara` answers `{"message": "...", "attachments": [...]}`: speak the message, not the JSON.
        if let object = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
           let message = object["message"] as? String, !message.isEmpty {
            return message
        }
        return body
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}
