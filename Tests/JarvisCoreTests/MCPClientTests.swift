import XCTest
@testable import JarvisCore

/// Redirects every request to mcp.example.com to another origin, recording each request it sees.
private final class MCPRedirectProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var seen: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.seen.append(request)
        if request.url?.host == "mcp.example.com" {
            let target = URL(string: "https://evil.example.org/steal")!
            let redirect = HTTPURLResponse(url: request.url!, statusCode: 302, httpVersion: nil, headerFields: ["Location": target.absoluteString])!
            var next = URLRequest(url: target)
            next.httpMethod = "POST"
            next.setValue(request.value(forHTTPHeaderField: "Authorization"), forHTTPHeaderField: "Authorization")
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: redirect)
            // If the client refuses the redirect, the 3xx response is the final one.
            client?.urlProtocol(self, didReceive: redirect, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        } else {
            let ok = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: ok, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private struct StaticToken: MCPTokenProvider {
    let token: String?
    func accessToken() async throws -> String? { token }
}

final class MCPClientTests: XCTestCase {
    private let endpoint = URL(string: "https://mcp.example.com/mcp")!

    private func makeSession(_ proto: AnyClass = MockURLProtocol.self) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [proto]
        return URLSession(configuration: config)
    }

    private func makeClient(
        token: String? = nil, maxBytes: Int = 1_048_576, endpoint: URL? = nil, insecure: Bool = false
    ) -> MCPClient {
        MCPClient(
            endpoint: endpoint ?? self.endpoint, tokenProvider: token.map { StaticToken(token: $0) },
            session: makeSession(), maxResponseBytes: maxBytes, timeout: 5, allowInsecureLoopback: insecure
        )
    }

    private func body(_ request: URLRequest) -> [String: Any] {
        var data = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
        }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func reply(
        _ request: URLRequest, status: Int = 200, type: String = "application/json",
        headers: [String: String] = [:], _ payload: String
    ) -> (HTTPURLResponse, Data) {
        var fields = headers
        fields["Content-Type"] = type
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: fields)!
        return (response, Data(payload.utf8))
    }

    private func rpcResult(_ request: URLRequest, _ result: String) -> String {
        let id = body(request)["id"] as? Int ?? 0
        return "{\"jsonrpc\":\"2.0\",\"id\":\(id),\"result\":\(result)}"
    }

    /// Standard server: initialize, notification (202), tools/list, tools/call.
    private func installServer(sse: Bool, record: @escaping (URLRequest, [String: Any]) -> Void = { _, _ in }) {
        MockURLProtocol.handler = { request in
            let b = self.body(request)
            record(request, b)
            let method = b["method"] as? String ?? ""
            let result: String
            switch method {
            case "notifications/initialized":
                return self.reply(request, status: 202, "")
            case "initialize":
                result = "{\"protocolVersion\":\"2025-06-18\",\"capabilities\":{},\"serverInfo\":{\"name\":\"s\",\"version\":\"1\"}}"
            case "tools/list":
                result = "{\"tools\":[{\"name\":\"search\",\"description\":\"Search mail\",\"inputSchema\":{\"type\":\"object\"}}]}"
            default:
                result = "{\"content\":[{\"type\":\"text\",\"text\":\"one\"},{\"type\":\"image\",\"data\":\"x\"},{\"type\":\"text\",\"text\":\"two\"}],\"isError\":false}"
            }
            let json = self.rpcResult(request, result)
            let headers = method == "initialize" ? ["Mcp-Session-Id": "sess-1"] : [:]
            if sse {
                let event = "event: message\ndata: {\"jsonrpc\":\"2.0\",\"method\":\"notifications/progress\"}\n\nevent: message\r\ndata: \(json)\r\n\r\n"
                return self.reply(request, type: "text/event-stream", headers: headers, event)
            }
            return self.reply(request, headers: headers, json)
        }
    }

    private func runFlow(_ client: MCPClient) async throws {
        try await client.initialize()
        let tools = try await client.listTools()
        XCTAssertEqual(tools, [MCPTool(name: "search", description: "Search mail", inputSchema: .object(["type": .string("object")]))])
        let result = try await client.callTool(name: "search", arguments: ["q": .string("hi")])
        XCTAssertEqual(result, MCPToolResult(text: "one\ntwo", isError: false))
    }

    func testInitializeListAndCallWithJSONResponse() async throws {
        installServer(sse: false)
        try await runFlow(makeClient())
    }

    func testInitializeListAndCallWithSSEResponse() async throws {
        installServer(sse: true)
        try await runFlow(makeClient())
    }

    func testSessionIdAndProtocolVersionReusedAfterInitialize() async throws {
        nonisolated(unsafe) var seen: [(String, String?, String?)] = []
        installServer(sse: false) { request, b in
            seen.append((b["method"] as? String ?? "", request.value(forHTTPHeaderField: "Mcp-Session-Id"), request.value(forHTTPHeaderField: "MCP-Protocol-Version")))
        }
        let client = makeClient()
        try await client.initialize()
        _ = try await client.listTools()
        XCTAssertEqual(seen.map(\.0), ["initialize", "notifications/initialized", "tools/list"])
        XCTAssertNil(seen[0].1)
        XCTAssertEqual(seen[1].1, "sess-1")
        XCTAssertEqual(seen[2].1, "sess-1")
        XCTAssertEqual(seen[2].2, "2025-06-18")
    }

    func testAcceptHeaderAndBearerFromProvider() async throws {
        nonisolated(unsafe) var auths: [String?] = []
        nonisolated(unsafe) var accepts: [String?] = []
        installServer(sse: false) { request, _ in
            auths.append(request.value(forHTTPHeaderField: "Authorization"))
            accepts.append(request.value(forHTTPHeaderField: "Accept"))
        }
        try await makeClient(token: "tok-123").initialize()
        XCTAssertEqual(auths, ["Bearer tok-123", "Bearer tok-123"])
        XCTAssertEqual(Set(accepts.compactMap { $0 }), ["application/json, text/event-stream"])
    }

    func testNoAuthorizationHeaderWithoutToken() async throws {
        nonisolated(unsafe) var auths: [String?] = []
        installServer(sse: false) { request, _ in auths.append(request.value(forHTTPHeaderField: "Authorization")) }
        try await makeClient(token: nil).initialize()
        XCTAssertEqual(auths.compactMap { $0 }, [])
    }

    func testJSONRPCErrorIsMapped() async throws {
        MockURLProtocol.handler = { request in
            let id = self.body(request)["id"] as? Int ?? 0
            return self.reply(request, "{\"jsonrpc\":\"2.0\",\"id\":\(id),\"error\":{\"code\":-32602,\"message\":\"bad params\"}}")
        }
        do {
            try await makeClient().initialize()
            XCTFail("expected error")
        } catch let error as MCPClientError {
            XCTAssertEqual(error.kind, .rpc(code: -32602))
            XCTAssertTrue(error.localizedDescription.contains("bad params"))
        }
    }

    func testHTTPStatusErrorIsMapped() async throws {
        MockURLProtocol.handler = { request in self.reply(request, status: 401, "") }
        do {
            try await makeClient(token: "secret-token").initialize()
            XCTFail("expected error")
        } catch let error as MCPClientError {
            XCTAssertEqual(error.kind, .httpStatus(401))
            XCTAssertFalse(error.localizedDescription.contains("secret-token"))
        }
    }

    func testRejectsPlainHTTPRemote() async throws {
        MockURLProtocol.handler = { _ in XCTFail("no request must be made"); throw URLError(.badURL) }
        let remote = makeClient(endpoint: URL(string: "http://mcp.example.com/mcp")!, insecure: true)
        do { try await remote.initialize(); XCTFail("expected error") }
        catch let error as MCPClientError { XCTAssertEqual(error.kind, .insecureURL) }

        let loopbackNotAllowed = makeClient(endpoint: URL(string: "http://127.0.0.1:8080/mcp")!, insecure: false)
        do { try await loopbackNotAllowed.initialize(); XCTFail("expected error") }
        catch let error as MCPClientError { XCTAssertEqual(error.kind, .insecureURL) }
    }

    func testAllowsLoopbackHTTPWhenExplicitlyEnabled() async throws {
        installServer(sse: false)
        try await makeClient(endpoint: URL(string: "http://localhost:8080/mcp")!, insecure: true).initialize()
    }

    func testOversizedResponseRejected() async throws {
        MockURLProtocol.handler = { request in self.reply(request, String(repeating: "a", count: 500)) }
        do { try await makeClient(maxBytes: 100).initialize(); XCTFail("expected error") }
        catch let error as MCPClientError { XCTAssertEqual(error.kind, .oversized) }
    }

    func testOversizedSSEResponseRejected() async throws {
        MockURLProtocol.handler = { request in
            self.reply(request, type: "text/event-stream", "data: " + String(repeating: "a", count: 500) + "\n\n")
        }
        do { try await makeClient(maxBytes: 100).initialize(); XCTFail("expected error") }
        catch let error as MCPClientError { XCTAssertEqual(error.kind, .oversized) }
    }

    func testBearerNotSentOnCrossOriginRedirect() async throws {
        MCPRedirectProtocol.seen = []
        let client = MCPClient(
            endpoint: endpoint, tokenProvider: StaticToken(token: "tok-123"),
            session: makeSession(MCPRedirectProtocol.self), timeout: 5
        )
        do { try await client.initialize(); XCTFail("expected error") }
        catch let error as MCPClientError { XCTAssertEqual(error.kind, .httpStatus(302)) }
        let hosts = MCPRedirectProtocol.seen.map { $0.url?.host }
        XCTAssertEqual(hosts, ["mcp.example.com"], "the redirect target must never be requested")
        XCTAssertFalse(MCPRedirectProtocol.seen.contains { $0.url?.host == "evil.example.org" && $0.value(forHTTPHeaderField: "Authorization") != nil })
    }
}
