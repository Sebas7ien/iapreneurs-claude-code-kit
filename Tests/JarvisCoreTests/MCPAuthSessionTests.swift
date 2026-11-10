import XCTest
import Darwin
@testable import JarvisCore

private final class AuthMemoryStore: MCPTokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [MCPTokenItem: String] = [:]

    func read(_ item: MCPTokenItem) throws -> String? { lock.withLock { values[item] } }
    func write(_ item: MCPTokenItem, _ value: String) throws { lock.withLock { values[item] = value } }
    func delete(_ item: MCPTokenItem) throws { lock.withLock { values[item] = nil } }
}

/// Fake authorization server behind the injectable `MCPHTTP`.
private final class AuthHTTPMock: @unchecked Sendable {
    private let lock = NSLock()
    private var tokenBodies: [String] = []
    var tokenStatus = 200
    var tokenDelay: UInt64 = 0
    var tokenResponse: @Sendable (Int) -> String = { n in
        #"{"access_token":"access-\#(n)","refresh_token":"refresh-\#(n)","token_type":"Bearer","expires_in":3600}"#
    }

    var tokenCalls: Int { lock.withLock { tokenBodies.count } }
    var lastTokenBody: String? { lock.withLock { tokenBodies.last } }

    var http: MCPHTTP {
        { [self] request in
            let url = request.url!
            func reply(_ status: Int, _ body: String) -> (Data, HTTPURLResponse) {
                (Data(body.utf8), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
            switch url.path {
            case "/.well-known/oauth-authorization-server":
                return reply(200, """
                    {"authorization_endpoint":"https://mcp.example.com/authorize",
                     "token_endpoint":"https://mcp.example.com/token",
                     "registration_endpoint":"https://mcp.example.com/register"}
                    """)
            case "/register":
                return reply(201, #"{"client_id":"client-1"}"#)
            case "/token":
                let call = lock.withLock { () -> Int in
                    tokenBodies.append(String(decoding: request.httpBody ?? Data(), as: UTF8.self))
                    return tokenBodies.count
                }
                if tokenDelay > 0 { try await Task.sleep(nanoseconds: tokenDelay) }
                return reply(tokenStatus, tokenStatus == 200 ? tokenResponse(call) : #"{"error":"invalid_grant"}"#)
            default:
                return reply(404, "")
            }
        }
    }
}

private func localGET(_ url: URL) async throws -> (Data, HTTPURLResponse) {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 3
    let (data, response) = try await URLSession(configuration: configuration).data(from: url)
    return (data, response as! HTTPURLResponse)
}

final class MCPAuthSessionTests: XCTestCase {
    private let resource = URL(string: "https://mcp.example.com/mcp")!
    private var keychainStore: KeychainTokenStore?

    override func tearDown() {
        try? keychainStore?.deleteAll()
        keychainStore = nil
        super.tearDown()
    }

    private func makeSession(_ mock: AuthHTTPMock, store: MCPTokenStore, now: @escaping @Sendable () -> Date = { Date() }) -> MCPAuthSession {
        MCPAuthSession(oauth: MCPOAuthClient(resource: resource, http: mock.http), store: store, now: now)
    }

    private func seed(_ store: MCPTokenStore, expiresIn: TimeInterval) throws {
        try store.write(.accessToken, "old-access")
        try store.write(.refreshToken, "refresh-0")
        try store.write(.clientID, "client-1")
        try store.write(.expiresAt, String(Date().addingTimeInterval(expiresIn).timeIntervalSince1970))
    }

    // MARK: Loopback

    func testLoopbackBindsOnlyLocalhostAndClosesAfterOneCallback() async throws {
        let server = MCPLoopbackServer()
        let port = try await server.start()
        let waiting = Task { try await server.waitForCallback(timeout: 5) }

        // Unknown path and non-GET do not consume the single slot.
        let (_, other) = try await localGET(URL(string: "http://127.0.0.1:\(port)/other")!)
        XCTAssertEqual(other.statusCode, 404)
        var post = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/callback")!)
        post.httpMethod = "POST"
        let (_, postResponse) = try await URLSession(configuration: .ephemeral).data(for: post)
        XCTAssertEqual((postResponse as? HTTPURLResponse)?.statusCode, 404)

        let (body, response) = try await localGET(URL(string: "http://127.0.0.1:\(port)/callback?code=abc&state=xyz")!)
        XCTAssertEqual(response.statusCode, 200)
        XCTAssertTrue(String(decoding: body, as: UTF8.self).contains("You can close this window"))

        let callback = try await waiting.value
        XCTAssertEqual(callback.absoluteString, "http://127.0.0.1:\(port)/callback?code=abc&state=xyz")

        // Closed after exactly one callback.
        try await Task.sleep(nanoseconds: 200_000_000)
        do {
            _ = try await localGET(URL(string: "http://127.0.0.1:\(port)/callback?code=again")!)
            XCTFail("second connection must be refused")
        } catch {}

        // Not reachable through a non-loopback interface address.
        let other2 = MCPLoopbackServer()
        let port2 = try await other2.start()
        defer { other2.stop() }
        if let address = nonLoopbackIPv4() {
            do {
                _ = try await localGET(URL(string: "http://\(address):\(port2)/callback")!)
                XCTFail("listener must not be reachable on \(address)")
            } catch {}
        }
    }

    func testLoopbackTimeoutAndCancellationCloseTheListener() async throws {
        let server = MCPLoopbackServer()
        let port = try await server.start()
        do {
            _ = try await server.waitForCallback(timeout: 0.3)
            XCTFail("expected timeout")
        } catch {
            XCTAssertTrue(error is MCPOAuthError)
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        do {
            _ = try await localGET(URL(string: "http://127.0.0.1:\(port)/callback?code=late")!)
            XCTFail("listener must be closed after timeout")
        } catch {}

        let cancelled = MCPLoopbackServer()
        _ = try await cancelled.start()
        let task = Task { try await cancelled.waitForCallback(timeout: 30) }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    // MARK: Keychain

    func testTokensPersistedInKeychainOnly() throws {
        let store = KeychainTokenStore(
            serverID: "test-\(UUID().uuidString)", service: "com.jarvis-anglais.mcp.tests-\(UUID().uuidString)")
        keychainStore = store
        let secrets: [MCPTokenItem: String] = [
            .accessToken: "kc-access-\(UUID().uuidString)",
            .refreshToken: "kc-refresh-\(UUID().uuidString)",
            .clientID: "kc-client-\(UUID().uuidString)",
            .expiresAt: "1234567890.5",
        ]
        for (item, value) in secrets { try store.write(item, value) }
        for (item, value) in secrets { XCTAssertEqual(try store.read(item), value) }

        // Overwrite (rotation) replaces, does not duplicate.
        try store.write(.refreshToken, "rotated")
        XCTAssertEqual(try store.read(.refreshToken), "rotated")

        let defaults = UserDefaults.standard.dictionaryRepresentation().description
        for value in secrets.values where value != "1234567890.5" {
            XCTAssertFalse(defaults.contains(value))
        }
        XCTAssertFalse(defaults.contains("rotated"))

        try store.deleteAll()
        for item in MCPTokenItem.allCases { XCTAssertNil(try store.read(item)) }
    }

    // MARK: Session

    func testNotConnectedReturnsNil() async throws {
        let session = makeSession(AuthHTTPMock(), store: AuthMemoryStore())
        let token = try await session.accessToken()
        XCTAssertNil(token)
        let connected = await session.isConnected
        XCTAssertFalse(connected)
    }

    func testFreshTokenIsReturnedWithoutRefresh() async throws {
        let mock = AuthHTTPMock()
        let store = AuthMemoryStore()
        try seed(store, expiresIn: 3600)
        let token = try await makeSession(mock, store: store).accessToken()
        XCTAssertEqual(token, "old-access")
        XCTAssertEqual(mock.tokenCalls, 0)
    }

    func testRefreshesWhenNearExpiryAndPersistsRotatedRefreshToken() async throws {
        let mock = AuthHTTPMock()
        let store = AuthMemoryStore()
        try seed(store, expiresIn: 30)
        let session = makeSession(mock, store: store)

        let token = try await session.accessToken()
        XCTAssertEqual(token, "access-1")
        XCTAssertEqual(mock.tokenCalls, 1)
        XCTAssertTrue(mock.lastTokenBody?.contains("refresh_token=refresh-0") == true)
        XCTAssertEqual(try store.read(.refreshToken), "refresh-1")
        XCTAssertEqual(try store.read(.accessToken), "access-1")

        // A fresh session (relaunch) reads the rotated token from the store and does not refresh again.
        let again = try await makeSession(mock, store: store).accessToken()
        XCTAssertEqual(again, "access-1")
        XCTAssertEqual(mock.tokenCalls, 1)
    }

    func testConcurrentCallsShareOneRefresh() async throws {
        let mock = AuthHTTPMock()
        mock.tokenDelay = 150_000_000
        let store = AuthMemoryStore()
        try seed(store, expiresIn: 10)
        let session = makeSession(mock, store: store)

        let tokens = try await withThrowingTaskGroup(of: String?.self) { group in
            for _ in 0..<6 { group.addTask { try await session.accessToken() } }
            var out: [String?] = []
            for try await token in group { out.append(token) }
            return out
        }
        XCTAssertEqual(mock.tokenCalls, 1)
        XCTAssertEqual(Set(tokens.compactMap { $0 }), ["access-1"])
        XCTAssertEqual(tokens.count, 6)
    }

    func testInvalidGrantWipesTokensAndReturnsNil() async throws {
        let mock = AuthHTTPMock()
        mock.tokenStatus = 400
        let store = AuthMemoryStore()
        try seed(store, expiresIn: 5)
        let session = makeSession(mock, store: store)

        let token = try await session.accessToken()
        XCTAssertNil(token)
        XCTAssertNil(try store.read(.accessToken))
        XCTAssertNil(try store.read(.refreshToken))
        let connected = await session.isConnected
        XCTAssertFalse(connected)
    }

    func testDisconnectWipesEverything() async throws {
        let store = AuthMemoryStore()
        try seed(store, expiresIn: 3600)
        let session = makeSession(AuthHTTPMock(), store: store)
        let before = try await session.accessToken()
        XCTAssertNotNil(before)

        try await session.disconnect()
        for item in MCPTokenItem.allCases { XCTAssertNil(try store.read(item)) }
        let after = try await session.accessToken()
        XCTAssertNil(after)
        let connected = await session.isConnected
        XCTAssertFalse(connected)
    }

    func testConnectStoresTokensAndClientID() async throws {
        let mock = AuthHTTPMock()
        let store = AuthMemoryStore()
        let session = makeSession(mock, store: store)
        try await session.connect(openURL: { url in
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
            let redirect = query.first { $0.name == "redirect_uri" }!.value!
            let state = query.first { $0.name == "state" }!.value!
            XCTAssertTrue(redirect.hasPrefix("http://127.0.0.1:"))
            _ = try await localGET(URL(string: "\(redirect)?code=the-code&state=\(state)")!)
        })
        XCTAssertEqual(try store.read(.accessToken), "access-1")
        XCTAssertEqual(try store.read(.refreshToken), "refresh-1")
        XCTAssertEqual(try store.read(.clientID), "client-1")
        XCTAssertTrue(mock.lastTokenBody?.contains("code=the-code") == true)
        let connected = await session.isConnected
        XCTAssertTrue(connected)
    }

    func testWrongStateIsRejected() async throws {
        let mock = AuthHTTPMock()
        let store = AuthMemoryStore()
        let session = makeSession(mock, store: store)
        do {
            try await session.connect(openURL: { url in
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
                let redirect = query.first { $0.name == "redirect_uri" }!.value!
                _ = try await localGET(URL(string: "\(redirect)?code=evil&state=forged")!)
            })
            XCTFail("expected state rejection")
        } catch {
            XCTAssertTrue(error is MCPOAuthError)
        }
        XCTAssertEqual(mock.tokenCalls, 0)
        XCTAssertNil(try store.read(.accessToken))
        XCTAssertNil(try store.read(.refreshToken))
    }
}

/// First non-loopback IPv4 address of this Mac (nil when offline).
private func nonLoopbackIPv4() -> String? {
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0, let first = head else { return nil }
    defer { freeifaddrs(head) }
    for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
        let entry = pointer.pointee
        guard let addr = entry.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
              (entry.ifa_flags & UInt32(IFF_LOOPBACK)) == 0, (entry.ifa_flags & UInt32(IFF_UP)) != 0 else { continue }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
            return String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
    }
    return nil
}
