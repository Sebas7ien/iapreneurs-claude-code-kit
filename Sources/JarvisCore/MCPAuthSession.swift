import Foundation
import Security

// MARK: - Token storage

public enum MCPTokenItem: String, CaseIterable, Sendable {
    case accessToken, refreshToken, clientID, expiresAt
}

/// Persistence for the OAuth material of ONE MCP server. Implementations must never log values.
public protocol MCPTokenStore: Sendable {
    func read(_ item: MCPTokenItem) throws -> String?
    func write(_ item: MCPTokenItem, _ value: String) throws
    func delete(_ item: MCPTokenItem) throws
}

public extension MCPTokenStore {
    /// Deletes every item, attempting all of them even if one fails.
    func deleteAll() throws {
        var firstError: Error?
        for item in MCPTokenItem.allCases {
            do { try delete(item) } catch { firstError = firstError ?? error }
        }
        if let firstError { throw firstError }
    }
}

/// Keychain generic-password items, one per (server, item). Device-bound, never synced, never UserDefaults.
public struct KeychainTokenStore: MCPTokenStore {
    public let serverID: String
    public let service: String

    public init(serverID: String, service: String = "com.jarvis-anglais.mcp") {
        self.serverID = serverID
        self.service = service
    }

    private func query(_ item: MCPTokenItem) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "\(serverID).\(item.rawValue)",
        ]
    }

    public func read(_ item: MCPTokenItem) throws -> String? {
        var request = query(item)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data else { throw Self.error(status) }
        return String(data: data, encoding: .utf8)
    }

    public func write(_ item: MCPTokenItem, _ value: String) throws {
        let data = Data(value.utf8)
        var status = SecItemUpdate(query(item) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query(item)
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(add as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Self.error(status) }
    }

    public func delete(_ item: MCPTokenItem) throws {
        let status = SecItemDelete(query(item) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Self.error(status) }
    }

    private static func error(_ status: OSStatus) -> MCPOAuthError {
        MCPOAuthError("Trousseau inaccessible (code \(status)).")
    }
}

// MARK: - Session

/// Owns the OAuth state of one MCP server: interactive connect, silent refresh, disconnect.
public actor MCPAuthSession: MCPTokenProvider {
    /// Refresh when the access token expires within this window.
    static let refreshMargin: TimeInterval = 60

    private let oauth: MCPOAuthClient
    private let store: MCPTokenStore
    private let now: @Sendable () -> Date
    private var metadata: MCPOAuthMetadata?
    private var cachedTokens: MCPTokens?
    private var refreshTask: Task<MCPTokens?, Error>?
    /// Bumped on disconnect so an in-flight refresh cannot resurrect wiped tokens.
    private var generation = 0

    public init(oauth: MCPOAuthClient, store: MCPTokenStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.oauth = oauth
        self.store = store
        self.now = now
    }

    public var isConnected: Bool {
        ((try? loadTokens()) ?? nil) != nil
    }

    /// The current bearer token, refreshed first if it expires within 60 s. `nil` when not connected
    /// (or when the refresh token was rejected, in which case the stored tokens are wiped).
    public func accessToken() async throws -> String? {
        guard let tokens = try loadTokens() else { return nil }
        if tokens.expiresAt.timeIntervalSince(now()) > Self.refreshMargin { return tokens.accessToken }
        if let refreshTask { return try await refreshTask.value?.accessToken }
        let task = Task { try await self.performRefresh() }
        refreshTask = task
        return try await task.value?.accessToken
    }

    /// Interactive flow: discover, register, PKCE, browser, loopback, exchange.
    public func connect(
        openURL: @Sendable (URL) async throws -> Void,
        clientName: String = "Jarvis",
        scope: String = "read",
        timeout: TimeInterval = 300,
        server: MCPLoopbackServer = MCPLoopbackServer()
    ) async throws {
        defer { server.stop() }
        let port = try await server.start()
        guard let redirectURI = URL(string: "http://127.0.0.1:\(port)\(MCPLoopbackServer.callbackPath)") else {
            throw MCPOAuthError("URL de redirection invalide.")
        }

        let found = try await oauth.discover()
        metadata = found
        // Register on every connect: the loopback port changes each time and servers match redirect_uri exactly.
        let clientID = try await oauth.register(metadata: found, redirectURI: redirectURI, clientName: clientName, scope: scope)
        try store.write(.clientID, clientID)

        let verifier = PKCE.makeVerifier()
        let state = PKCE.makeState()
        let authorizationURL = oauth.authorizationURL(
            metadata: found, clientID: clientID, redirectURI: redirectURI,
            challenge: PKCE.challenge(for: verifier), state: state, scope: scope)
        try await openURL(authorizationURL)

        let callback = try await server.waitForCallback(timeout: timeout)
        let code = try oauth.parseCallback(callback, expectedState: state)
        let tokens = try await oauth.exchange(
            code: code, verifier: verifier, clientID: clientID, redirectURI: redirectURI,
            metadata: found, now: now())
        try saveTokens(tokens)
    }

    /// Deletes every stored MCP item (tokens and client_id) and forgets the in-memory state.
    public func disconnect() throws {
        generation += 1
        refreshTask?.cancel()
        refreshTask = nil
        cachedTokens = nil
        metadata = nil
        try store.deleteAll()
    }

    // MARK: Internals

    private func performRefresh() async throws -> MCPTokens? {
        defer { refreshTask = nil }
        let started = generation
        guard let current = try loadTokens(),
              let refreshToken = current.refreshToken,
              let clientID = try store.read(.clientID) else { return nil }
        let endpoints: MCPOAuthMetadata
        if let metadata {
            endpoints = metadata
        } else {
            endpoints = try await oauth.discover()
            metadata = endpoints
        }
        do {
            let renewed = try await oauth.refresh(
                refreshToken: refreshToken, clientID: clientID, metadata: endpoints, now: now())
            guard started == generation else { return nil }
            // The server rotates refresh tokens: persist the new one before anything else.
            try saveTokens(renewed)
            return renewed
        } catch let error as MCPOAuthError where error.message.contains("invalid_grant") {
            if started == generation { try? wipeTokens() }
            return nil
        }
    }

    private func loadTokens() throws -> MCPTokens? {
        if let cachedTokens { return cachedTokens }
        guard let access = try store.read(.accessToken),
              let expiry = try store.read(.expiresAt).flatMap(Double.init) else { return nil }
        let tokens = MCPTokens(
            accessToken: access, refreshToken: try store.read(.refreshToken),
            expiresAt: Date(timeIntervalSince1970: expiry))
        cachedTokens = tokens
        return tokens
    }

    private func saveTokens(_ tokens: MCPTokens) throws {
        cachedTokens = tokens
        if let refresh = tokens.refreshToken { try store.write(.refreshToken, refresh) }
        try store.write(.accessToken, tokens.accessToken)
        try store.write(.expiresAt, String(tokens.expiresAt.timeIntervalSince1970))
    }

    private func wipeTokens() throws {
        cachedTokens = nil
        for item in [MCPTokenItem.accessToken, .refreshToken, .expiresAt] { try store.delete(item) }
    }
}
