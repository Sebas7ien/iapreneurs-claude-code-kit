import Foundation
import Security
import CryptoKit

/// Injectable HTTP transport so the OAuth flow can be tested without a network.
public typealias MCPHTTP = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

public struct MCPOAuthMetadata: Sendable, Equatable {
    public let authorizationEndpoint: URL
    public let tokenEndpoint: URL
    public let registrationEndpoint: URL?

    public init(authorizationEndpoint: URL, tokenEndpoint: URL, registrationEndpoint: URL?) {
        self.authorizationEndpoint = authorizationEndpoint
        self.tokenEndpoint = tokenEndpoint
        self.registrationEndpoint = registrationEndpoint
    }
}

/// OAuth tokens. Never printed: `description` and `debugDescription` redact the secrets.
public struct MCPTokens: Sendable, Equatable, Codable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let accessToken: String
    public let refreshToken: String?
    public let expiresAt: Date

    public init(accessToken: String, refreshToken: String?, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }

    public var description: String { "MCPTokens(<redacted>, expiresAt: \(expiresAt))" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

/// Error whose message never contains tokens, codes or verifiers.
public struct MCPOAuthError: Error, LocalizedError, Equatable {
    public let message: String

    public init(_ message: String) { self.message = message }

    public var errorDescription: String? { message }
}

public enum PKCE {
    /// 32 random bytes, base64url without padding: 43 unreserved characters (RFC 7636 §4.1).
    public static func makeVerifier() -> String {
        base64URL(randomBytes(32))
    }

    /// `BASE64URL(SHA256(verifier))` (RFC 7636 §4.2, S256).
    public static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    public static func makeState() -> String {
        base64URL(randomBytes(32))
    }

    private static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
        return Data(bytes)
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// OAuth 2.1 pieces for an MCP client: public client, PKCE S256, dynamic client registration, no client secret.
public struct MCPOAuthClient: Sendable {
    public let resource: URL
    private let http: MCPHTTP

    public init(resource: URL, http: @escaping MCPHTTP) {
        self.resource = resource
        self.http = http
    }

    // MARK: Discovery

    /// RFC 9728 protected-resource metadata -> authorization server -> RFC 8414 metadata.
    /// Falls back to the resource origin when the protected-resource document is missing.
    public func discover() async throws -> MCPOAuthMetadata {
        guard let origin = Self.origin(of: resource) else {
            throw MCPOAuthError("URL du serveur MCP invalide.")
        }
        var issuer = origin
        let resourcePath = resource.path == "/" ? "" : resource.path
        if let data = try await getJSON(origin + "/.well-known/oauth-protected-resource" + resourcePath),
           let servers = data["authorization_servers"] as? [String],
           let first = servers.first {
            guard let url = URL(string: first), Self.sameOrigin(url, resource) else {
                throw MCPOAuthError("Serveur d'autorisation hors de l'origine du serveur MCP : refusé.")
            }
            issuer = first.hasSuffix("/") ? String(first.dropLast()) : first
        }
        let issuerURL = URL(string: issuer)!
        let metadataPath = issuerURL.path == "/" ? "" : issuerURL.path
        var json = try await getJSON(origin + "/.well-known/oauth-authorization-server" + metadataPath)
        if json == nil, !metadataPath.isEmpty {
            json = try await getJSON(origin + "/.well-known/oauth-authorization-server")
        }
        guard let json else { throw MCPOAuthError("Métadonnées OAuth introuvables.") }

        let authorization = try endpoint(json, "authorization_endpoint")
        let token = try endpoint(json, "token_endpoint")
        let registration: URL? = json["registration_endpoint"] == nil ? nil : try endpoint(json, "registration_endpoint")
        guard let authorization, let token else { throw MCPOAuthError("Métadonnées OAuth incomplètes.") }
        return MCPOAuthMetadata(authorizationEndpoint: authorization, tokenEndpoint: token, registrationEndpoint: registration)
    }

    // MARK: Registration

    /// Dynamic client registration (RFC 7591) as a public client. Returns the `client_id`.
    public func register(
        metadata: MCPOAuthMetadata, redirectURI: URL, clientName: String, scope: String = ""
    ) async throws -> String {
        guard let endpoint = metadata.registrationEndpoint else {
            throw MCPOAuthError("Le serveur n'autorise pas l'enregistrement dynamique de client.")
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var body: [String: Any] = [
            "client_name": clientName,
            "redirect_uris": [redirectURI.absoluteString],
            "grant_types": ["authorization_code", "refresh_token"],
            "response_types": ["code"],
            "token_endpoint_auth_method": "none",
        ]
        // Servers match the requested scope against the one registered here (else `invalid_scope`).
        if !scope.isEmpty { body["scope"] = scope }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await http(request)
        guard (200..<300).contains(response.statusCode) else {
            throw MCPOAuthError("Enregistrement du client refusé (HTTP \(response.statusCode)).")
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let clientID = json["client_id"] as? String, !clientID.isEmpty else {
            throw MCPOAuthError("Réponse d'enregistrement illisible.")
        }
        return clientID
    }

    // MARK: Authorization

    public func authorizationURL(
        metadata: MCPOAuthMetadata, clientID: String, redirectURI: URL,
        challenge: String, state: String, scope: String
    ) -> URL {
        var components = URLComponents(url: metadata.authorizationEndpoint, resolvingAgainstBaseURL: false)!
        var items = components.queryItems ?? []
        items += [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "resource", value: resource.absoluteString),
        ]
        if !scope.isEmpty { items.append(URLQueryItem(name: "scope", value: scope)) }
        components.queryItems = items
        // URLComponents leaves ":" "/" "?" unescaped in query values; encode everything outside the unreserved set.
        components.percentEncodedQuery = items.map {
            "\(Self.formEncode($0.name))=\(Self.formEncode($0.value ?? ""))"
        }.joined(separator: "&")
        return components.url!
    }

    /// Extracts the authorization code from the redirect, checking `state` first.
    public func parseCallback(_ url: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let state = value("state"), state == expectedState else {
            throw MCPOAuthError("Réponse d'autorisation rejetée : paramètre state invalide.")
        }
        if let error = value("error") {
            throw MCPOAuthError("Autorisation refusée par le serveur (\(Self.safeCode(error))).")
        }
        guard let code = value("code"), !code.isEmpty else {
            throw MCPOAuthError("Réponse d'autorisation sans code.")
        }
        return code
    }

    // MARK: Token endpoint

    public func exchange(
        code: String, verifier: String, clientID: String, redirectURI: URL,
        metadata: MCPOAuthMetadata, now: Date = Date()
    ) async throws -> MCPTokens {
        try await tokenRequest([
            ("grant_type", "authorization_code"),
            ("code", code),
            ("code_verifier", verifier),
            ("client_id", clientID),
            ("redirect_uri", redirectURI.absoluteString),
            ("resource", resource.absoluteString),
        ], metadata: metadata, now: now, fallbackRefresh: nil)
    }

    /// Refresh tokens rotate server-side: callers must persist the returned `refreshToken`.
    public func refresh(
        refreshToken: String, clientID: String, metadata: MCPOAuthMetadata, now: Date = Date()
    ) async throws -> MCPTokens {
        try await tokenRequest([
            ("grant_type", "refresh_token"),
            ("refresh_token", refreshToken),
            ("client_id", clientID),
            ("resource", resource.absoluteString),
        ], metadata: metadata, now: now, fallbackRefresh: refreshToken)
    }

    private func tokenRequest(
        _ fields: [(String, String)], metadata: MCPOAuthMetadata, now: Date, fallbackRefresh: String?
    ) async throws -> MCPTokens {
        var request = URLRequest(url: metadata.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(fields.map { "\(Self.formEncode($0.0))=\(Self.formEncode($0.1))" }
            .joined(separator: "&").utf8)
        let (data, response) = try await http(request)
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard (200..<300).contains(response.statusCode) else {
            let code = (json?["error"] as? String).map(Self.safeCode)
            throw MCPOAuthError("Échange de jeton refusé (HTTP \(response.statusCode)\(code.map { ", \($0)" } ?? "")).")
        }
        guard let json, let access = json["access_token"] as? String, !access.isEmpty else {
            throw MCPOAuthError("Réponse de jeton illisible.")
        }
        if let type = json["token_type"] as? String, type.lowercased() != "bearer" {
            throw MCPOAuthError("Type de jeton non pris en charge.")
        }
        let lifetime = (json["expires_in"] as? NSNumber)?.doubleValue ?? 3600
        let newRefresh = (json["refresh_token"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return MCPTokens(
            accessToken: access,
            refreshToken: newRefresh ?? fallbackRefresh,
            expiresAt: now.addingTimeInterval(lifetime)
        )
    }

    // MARK: Helpers

    /// GET returning a JSON object, or nil on 404 (so callers can fall back). Other failures throw.
    private func getJSON(_ urlString: String) async throws -> [String: Any]? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http(request)
        if response.statusCode == 404 { return nil }
        guard (200..<300).contains(response.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw MCPOAuthError("Découverte OAuth impossible (HTTP \(response.statusCode)).")
        }
        return json
    }

    /// Reads a URL field and enforces https (loopback http only when the resource itself is) and same origin.
    private func endpoint(_ json: [String: Any], _ key: String) throws -> URL? {
        guard let string = json[key] as? String else { return nil }
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased() else {
            throw MCPOAuthError("Endpoint OAuth invalide (\(key)).")
        }
        let resourceIsLoopbackHTTP = resource.scheme?.lowercased() == "http" && Self.isLoopback(resource)
        guard scheme == "https" || (scheme == "http" && resourceIsLoopbackHTTP) else {
            throw MCPOAuthError("Endpoint OAuth non sécurisé refusé (\(key)).")
        }
        guard Self.sameOrigin(url, resource) else {
            throw MCPOAuthError("Endpoint OAuth hors de l'origine du serveur MCP refusé (\(key)).")
        }
        return url
    }

    private static func isLoopback(_ url: URL) -> Bool {
        ["127.0.0.1", "localhost", "::1"].contains(url.host?.lowercased() ?? "")
    }

    private static func normalizedOrigin(_ url: URL) -> (String, String, Int)? {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else { return nil }
        let port = url.port ?? (scheme == "https" ? 443 : scheme == "http" ? 80 : -1)
        return (scheme, host, port)
    }

    static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        guard let x = normalizedOrigin(a), let y = normalizedOrigin(b) else { return false }
        return x == y
    }

    private static func origin(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), let host = url.host else { return nil }
        let hostPart = host.contains(":") ? "[\(host)]" : host
        return "\(scheme)://\(hostPart)" + (url.port.map { ":\($0)" } ?? "")
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func formEncode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    /// OAuth error codes are `[A-Za-z0-9_-]`; anything else (possibly attacker-controlled text) is dropped.
    private static func safeCode(_ raw: String) -> String {
        let ok = !raw.isEmpty && raw.count <= 64
            && raw.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-")).contains($0) }
        return ok ? raw : "unknown_error"
    }
}
