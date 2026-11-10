import XCTest
@testable import JarvisCore

/// Records requests and answers from a route table; no network.
private final class OAuthHTTPStub: @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return _requests }
    let routes: @Sendable (URLRequest) -> (Int, Any)?

    init(routes: @escaping @Sendable (URLRequest) -> (Int, Any)?) { self.routes = routes }

    var http: MCPHTTP {
        { [self] request in
            record(request)
            let (status, object) = routes(request) ?? (404, [String: String]())
            let data = try JSONSerialization.data(withJSONObject: object)
            return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private func record(_ request: URLRequest) { lock.withLock { _requests.append(request) } }

    func bodyString(_ index: Int) -> String {
        String(decoding: requests[index].httpBody ?? Data(), as: UTF8.self)
    }
}

final class MCPOAuthTests: XCTestCase {
    private let resource = URL(string: "https://api.example.com/mcp/mcp")!
    private let redirect = URL(string: "http://127.0.0.1:51234/callback")!
    private let metadata = MCPOAuthMetadata(
        authorizationEndpoint: URL(string: "https://api.example.com/authorize")!,
        tokenEndpoint: URL(string: "https://api.example.com/token")!,
        registrationEndpoint: URL(string: "https://api.example.com/register")!)

    private func client(_ recorder: OAuthHTTPStub, resource: URL? = nil) -> MCPOAuthClient {
        MCPOAuthClient(resource: resource ?? self.resource, http: recorder.http)
    }

    private func form(_ body: String) -> [String: String] {
        var result: [String: String] = [:]
        for pair in body.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
            result[parts[0]] = parts[1].removingPercentEncoding
        }
        return result
    }

    // MARK: PKCE

    func testPKCEChallengeMatchesRFC7636Vector() {
        XCTAssertEqual(PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
                       "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testVerifierIsUnreservedAndRandom() {
        let a = PKCE.makeVerifier(), b = PKCE.makeVerifier()
        XCTAssertEqual(a.count, 43)
        XCTAssertNotEqual(a, b)
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        XCTAssertTrue(a.unicodeScalars.allSatisfy(allowed.contains))
        XCTAssertEqual(PKCE.challenge(for: a).count, 43)
        XCTAssertGreaterThanOrEqual(PKCE.makeState().count, 32)
    }

    // MARK: Callback

    func testCallbackReturnsCode() throws {
        let c = client(OAuthHTTPStub { _ in nil })
        let url = URL(string: "http://127.0.0.1:51234/callback?code=abc&state=xyz")!
        XCTAssertEqual(try c.parseCallback(url, expectedState: "xyz"), "abc")
    }

    func testCallbackWithWrongStateRejected() {
        let c = client(OAuthHTTPStub { _ in nil })
        for query in ["code=SECRETCODE&state=other", "code=SECRETCODE"] {
            let url = URL(string: "http://127.0.0.1:51234/callback?\(query)")!
            XCTAssertThrowsError(try c.parseCallback(url, expectedState: "xyz")) { error in
                XCTAssertFalse((error as? MCPOAuthError)?.message.contains("SECRETCODE") ?? true)
            }
        }
    }

    func testCallbackErrorParamRejected() {
        let c = client(OAuthHTTPStub { _ in nil })
        let url = URL(string: "http://127.0.0.1:51234/callback?error=access_denied&state=xyz")!
        XCTAssertThrowsError(try c.parseCallback(url, expectedState: "xyz")) { error in
            XCTAssertTrue((error as? MCPOAuthError)?.message.contains("access_denied") ?? false)
        }
        let evil = URL(string: "http://127.0.0.1:1/c?error=%3Cscript%3E&state=xyz")!
        XCTAssertThrowsError(try c.parseCallback(evil, expectedState: "xyz")) { error in
            XCTAssertFalse((error as? MCPOAuthError)?.message.contains("script") ?? true)
        }
    }

    // MARK: Authorization URL

    func testAuthorizationURLParameters() throws {
        let url = client(OAuthHTTPStub { _ in nil }).authorizationURL(
            metadata: metadata, clientID: "cid", redirectURI: redirect,
            challenge: "CH", state: "ST", scope: "read")
        let items = Dictionary(uniqueKeysWithValues:
            URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
        XCTAssertEqual(url.host, "api.example.com")
        XCTAssertEqual(items["response_type"], "code")
        XCTAssertEqual(items["client_id"], "cid")
        XCTAssertEqual(items["redirect_uri"], redirect.absoluteString)
        XCTAssertEqual(items["code_challenge"], "CH")
        XCTAssertEqual(items["code_challenge_method"], "S256")
        XCTAssertEqual(items["state"], "ST")
        XCTAssertEqual(items["scope"], "read")
        XCTAssertEqual(items["resource"], resource.absoluteString)
        XCTAssertNil(items["client_secret"])
    }

    // MARK: Discovery

    private func discoveryRoutes(authEndpoint: String = "https://api.example.com/authorize",
                                 tokenEndpoint: String = "https://api.example.com/token",
                                 registration: String? = "https://api.example.com/register",
                                 withProtectedResource: Bool = true) -> OAuthHTTPStub {
        OAuthHTTPStub { request in
            switch request.url!.absoluteString {
            case "https://api.example.com/.well-known/oauth-protected-resource/mcp/mcp" where withProtectedResource:
                return (200, ["resource": "https://api.example.com/mcp/mcp",
                              "authorization_servers": ["https://api.example.com/"]])
            case "https://api.example.com/.well-known/oauth-authorization-server":
                var json: [String: Any] = ["issuer": "https://api.example.com/",
                                           "authorization_endpoint": authEndpoint,
                                           "token_endpoint": tokenEndpoint]
                if let registration { json["registration_endpoint"] = registration }
                return (200, json)
            default: return nil
            }
        }
    }

    func testDiscoveryFollowsProtectedResourceMetadata() async throws {
        let recorder = discoveryRoutes()
        let found = try await client(recorder).discover()
        XCTAssertEqual(found, metadata)
        XCTAssertEqual(recorder.requests.first?.url?.path, "/.well-known/oauth-protected-resource/mcp/mcp")
    }

    func testDiscoveryFallsBackToOriginMetadata() async throws {
        let found = try await client(discoveryRoutes(withProtectedResource: false)).discover()
        XCTAssertEqual(found, metadata)
    }

    func testDiscoveryRejectsCrossOriginEndpoints() async {
        let cases: [OAuthHTTPStub] = [
            discoveryRoutes(authEndpoint: "https://evil.example.net/authorize"),
            discoveryRoutes(tokenEndpoint: "https://evil.example.net/token"),
            discoveryRoutes(registration: "https://evil.example.net/register"),
            discoveryRoutes(tokenEndpoint: "http://api.example.com/token"),
            discoveryRoutes(authEndpoint: "https://api.example.com:8443/authorize"),
        ]
        for recorder in cases {
            do {
                _ = try await client(recorder).discover()
                XCTFail("expected rejection")
            } catch {
                XCTAssertTrue(error is MCPOAuthError)
            }
        }
    }

    func testDiscoveryRejectsCrossOriginAuthorizationServer() async {
        let recorder = OAuthHTTPStub { request in
            request.url!.path.contains("oauth-protected-resource")
                ? (200, ["authorization_servers": ["https://evil.example.net"]]) : nil
        }
        do {
            _ = try await client(recorder).discover()
            XCTFail("expected rejection")
        } catch {
            XCTAssertTrue(error is MCPOAuthError)
        }
        XCTAssertEqual(recorder.requests.count, 1, "must not fetch metadata from a foreign origin")
    }

    func testDiscoveryAllowsLoopbackHTTPWhenResourceIsLoopback() async throws {
        let local = URL(string: "http://127.0.0.1:8000/mcp/mcp")!
        let recorder = OAuthHTTPStub { request in
            request.url!.path == "/.well-known/oauth-authorization-server"
                ? (200, ["authorization_endpoint": "http://127.0.0.1:8000/authorize",
                         "token_endpoint": "http://127.0.0.1:8000/token"]) : nil
        }
        let found = try await client(recorder, resource: local).discover()
        XCTAssertNil(found.registrationEndpoint)
        XCTAssertEqual(found.tokenEndpoint.absoluteString, "http://127.0.0.1:8000/token")
    }

    // MARK: Registration

    func testRegisterSendsPublicClientBody() async throws {
        let recorder = OAuthHTTPStub { _ in (201, ["client_id": "new-client"]) }
        let id = try await client(recorder).register(metadata: metadata, redirectURI: redirect, clientName: "Jarvis")
        XCTAssertEqual(id, "new-client")
        let request = recorder.requests[0]
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url, metadata.registrationEndpoint)
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        XCTAssertEqual(body["token_endpoint_auth_method"] as? String, "none")
        XCTAssertEqual(body["redirect_uris"] as? [String], [redirect.absoluteString])
        XCTAssertEqual(body["client_name"] as? String, "Jarvis")
        XCTAssertEqual(body["grant_types"] as? [String], ["authorization_code", "refresh_token"])
        XCTAssertEqual(body["response_types"] as? [String], ["code"])
        XCTAssertNil(body["client_secret"])
    }

    /// Regression: Clara OS answered `invalid_scope` ("Client was not registered with scope") because DCR declared no scope.
    func testRegisterDeclaresScopeAndEmptyScopeIsOmittedFromAuthorizationURL() async throws {
        let recorder = OAuthHTTPStub { _ in (201, ["client_id": "new-client"]) }
        _ = try await client(recorder).register(
            metadata: metadata, redirectURI: redirect, clientName: "Jarvis", scope: "read")
        let body = try JSONSerialization.jsonObject(with: recorder.requests[0].httpBody!) as! [String: Any]
        XCTAssertEqual(body["scope"] as? String, "read")

        let url = client(OAuthHTTPStub { _ in nil }).authorizationURL(
            metadata: metadata, clientID: "cid", redirectURI: redirect, challenge: "CH", state: "ST", scope: "")
        let items = Dictionary(uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!
            .queryItems!.map { ($0.name, $0.value) })
        XCTAssertNil(items["scope"])
    }

    func testRegisterFailsWithoutEndpointOrOnHTTPError() async {
        let noReg = MCPOAuthMetadata(authorizationEndpoint: metadata.authorizationEndpoint,
                                     tokenEndpoint: metadata.tokenEndpoint, registrationEndpoint: nil)
        do {
            _ = try await client(OAuthHTTPStub { _ in nil }).register(metadata: noReg, redirectURI: redirect, clientName: "J")
            XCTFail("expected error")
        } catch { XCTAssertTrue(error is MCPOAuthError) }
        do {
            _ = try await client(OAuthHTTPStub { _ in (429, ["error": "slow_down"]) })
                .register(metadata: metadata, redirectURI: redirect, clientName: "J")
            XCTFail("expected error")
        } catch { XCTAssertTrue(error is MCPOAuthError) }
    }

    // MARK: Token endpoint

    func testExchangeSendsFormBodyWithoutSecretAndComputesExpiry() async throws {
        let recorder = OAuthHTTPStub { _ in
            (200, ["access_token": "AT", "token_type": "Bearer", "expires_in": 3600, "refresh_token": "RT1"])
        }
        let now = Date(timeIntervalSince1970: 1_000_000)
        let tokens = try await client(recorder).exchange(
            code: "the code/+", verifier: "VER", clientID: "cid", redirectURI: redirect,
            metadata: metadata, now: now)
        XCTAssertEqual(tokens.accessToken, "AT")
        XCTAssertEqual(tokens.refreshToken, "RT1")
        XCTAssertEqual(tokens.expiresAt, now.addingTimeInterval(3600))

        let request = recorder.requests[0]
        XCTAssertEqual(request.url, metadata.tokenEndpoint)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
        let fields = form(recorder.bodyString(0))
        XCTAssertEqual(fields["grant_type"], "authorization_code")
        XCTAssertEqual(fields["code"], "the code/+")
        XCTAssertEqual(fields["code_verifier"], "VER")
        XCTAssertEqual(fields["client_id"], "cid")
        XCTAssertEqual(fields["redirect_uri"], redirect.absoluteString)
        XCTAssertEqual(fields["resource"], resource.absoluteString)
        XCTAssertNil(fields["client_secret"])
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertFalse(recorder.bodyString(0).contains("the code/+"), "values must be percent-encoded")
    }

    func testRefreshRotatesRefreshToken() async throws {
        let recorder = OAuthHTTPStub { _ in (200, ["access_token": "AT2", "expires_in": 1800, "refresh_token": "RT2"]) }
        let now = Date(timeIntervalSince1970: 5)
        let tokens = try await client(recorder).refresh(refreshToken: "RT1", clientID: "cid", metadata: metadata, now: now)
        XCTAssertEqual(tokens.refreshToken, "RT2")
        XCTAssertEqual(tokens.expiresAt, now.addingTimeInterval(1800))
        let fields = form(recorder.bodyString(0))
        XCTAssertEqual(fields["grant_type"], "refresh_token")
        XCTAssertEqual(fields["refresh_token"], "RT1")
        XCTAssertEqual(fields["client_id"], "cid")
        XCTAssertNil(fields["client_secret"])
    }

    func testRefreshKeepsOldRefreshTokenWhenOmitted() async throws {
        let recorder = OAuthHTTPStub { _ in (200, ["access_token": "AT2", "expires_in": 60]) }
        let tokens = try await client(recorder).refresh(refreshToken: "RT1", clientID: "cid", metadata: metadata)
        XCTAssertEqual(tokens.refreshToken, "RT1")
    }

    func testTokenErrorsNeverLeakSecrets() async {
        let recorder = OAuthHTTPStub { _ in (400, ["error": "invalid_grant", "error_description": "bad RT-SECRET"]) }
        do {
            _ = try await client(recorder).refresh(refreshToken: "RT-SECRET", clientID: "cid", metadata: metadata)
            XCTFail("expected error")
        } catch {
            let text = (error as? MCPOAuthError)?.message ?? ""
            XCTAssertTrue(text.contains("invalid_grant"))
            XCTAssertFalse(text.contains("RT-SECRET"))
        }
        do {
            _ = try await client(OAuthHTTPStub { _ in (200, ["foo": "bar"]) })
                .exchange(code: "C0DE", verifier: "V3R", clientID: "cid", redirectURI: redirect, metadata: metadata)
            XCTFail("expected error")
        } catch {
            let text = error.localizedDescription
            XCTAssertFalse(text.contains("C0DE") || text.contains("V3R"))
        }
    }

    func testTokensAreNeverPrinted() {
        let tokens = MCPTokens(accessToken: "TOPSECRET-AT", refreshToken: "TOPSECRET-RT", expiresAt: Date())
        for text in [String(describing: tokens), String(reflecting: tokens), "\(tokens)"] {
            XCTAssertFalse(text.contains("TOPSECRET"))
        }
        var dumped = ""
        dump(tokens, to: &dumped)
        XCTAssertFalse(dumped.contains("TOPSECRET"))
    }

    func testTokensCodableRoundTrip() throws {
        let tokens = MCPTokens(accessToken: "a", refreshToken: nil, expiresAt: Date(timeIntervalSince1970: 100))
        XCTAssertEqual(try JSONDecoder().decode(MCPTokens.self, from: JSONEncoder().encode(tokens)), tokens)
    }
}
