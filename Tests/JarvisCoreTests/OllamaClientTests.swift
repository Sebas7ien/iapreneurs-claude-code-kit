import XCTest
@testable import JarvisCore

final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let (response, data) = try Self.handler!(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class OllamaClientTests: XCTestCase {
    private func makeClient() -> OllamaClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return OllamaClient(model: "test-model", session: URLSession(configuration: config))
    }

    private func response(_ request: URLRequest, status: Int = 200) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    func testStreamsFragmentsAndSendsSystemPrompt() async throws {
        nonisolated(unsafe) var sentBody: [String: Any] = [:]
        MockURLProtocol.handler = { request in
            let stream = request.httpBodyStream!
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            sentBody = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            let ndjson = """
            {"message":{"role":"assistant","content":"Bon"},"done":false}
            {"message":{"role":"assistant","content":"jour"},"done":false}
            {"message":{"role":"assistant","content":""},"done":true}

            """
            return (self.response(request), Data(ndjson.utf8))
        }
        let reply = try await makeClient().reply(to: "Salut")
        XCTAssertEqual(reply, "Bonjour")
        XCTAssertEqual(sentBody["model"] as? String, "test-model")
        XCTAssertEqual(sentBody["stream"] as? Bool, true)
        XCTAssertEqual(sentBody["think"] as? String, "low")
        let messages = sentBody["messages"] as! [[String: String]]
        XCTAssertEqual(messages.first?["role"], "system")
        XCTAssertEqual(messages.first?["content"], OllamaClient.systemPrompt)
        XCTAssertEqual(messages.last, ["role": "user", "content": "Salut"])
    }

    private let openAppTool = ToolDefinition(
        name: "open_app", description: "Open a Mac app",
        parameters: .object(["type": .string("object"), "properties": .object(["name": .object(["type": .string("string")])])])
    )

    private func collect(_ client: OllamaClient, _ prompt: String, tools: [ToolDefinition]) async throws -> [ChatEvent] {
        var out: [ChatEvent] = []
        for try await e in client.events(messages: [ChatMessage(role: "user", content: prompt)], tools: tools) { out.append(e) }
        return out
    }

    func testCustomSystemPromptReplacesDefault() async throws {
        nonisolated(unsafe) var sentMessages: [[String: String]] = []
        MockURLProtocol.handler = { request in
            let stream = request.httpBodyStream!
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            sentMessages = (try JSONSerialization.jsonObject(with: data) as! [String: Any])["messages"] as! [[String: String]]
            return (self.response(request), Data("{\"message\":{\"role\":\"assistant\",\"content\":\"ok\"},\"done\":true}\n".utf8))
        }
        let history = [ChatMessage(role: "user", content: "a"), ChatMessage(role: "assistant", content: "b")]
        for try await _ in makeClient().events(messages: history + [ChatMessage(role: "user", content: "c")], tools: [], system: "PRACTICE") {}
        XCTAssertEqual(sentMessages.map { $0["content"] }, ["PRACTICE", "a", "b", "c"])
    }

    func testToolCallIsEmittedAndToolsAreSent() async throws {
        nonisolated(unsafe) var sentTools: [[String: Any]]?
        MockURLProtocol.handler = { request in
            let stream = request.httpBodyStream!
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            sentTools = (try JSONSerialization.jsonObject(with: data) as! [String: Any])["tools"] as? [[String: Any]]
            let ndjson = """
            {"message":{"role":"assistant","content":"","tool_calls":[{"function":{"name":"open_app","arguments":{"name":"Notes"}}}]},"done":false}
            {"message":{"role":"assistant","content":""},"done":true}

            """
            return (self.response(request), Data(ndjson.utf8))
        }
        let events = try await collect(makeClient(), "Ouvre Notes", tools: [openAppTool])
        XCTAssertEqual(events, [.toolCall(name: "open_app", arguments: ["name": .string("Notes")])])
        XCTAssertEqual(sentTools?.first?["type"] as? String, "function")
        XCTAssertEqual((sentTools?.first?["function"] as? [String: Any])?["name"] as? String, "open_app")
    }

    func testTextOnlyStreamWithToolsYieldsText() async throws {
        MockURLProtocol.handler = { request in
            let ndjson = """
            {"message":{"role":"assistant","content":"Salut"},"done":false}
            {"message":{"role":"assistant","content":""},"done":true}

            """
            return (self.response(request), Data(ndjson.utf8))
        }
        let events = try await collect(makeClient(), "Salut", tools: [openAppTool])
        XCTAssertEqual(events, [.text("Salut")])
    }

    func testNoToolsKeyWhenToolsEmpty() async throws {
        nonisolated(unsafe) var body: [String: Any] = [:]
        MockURLProtocol.handler = { request in
            let stream = request.httpBodyStream!
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            body = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            return (self.response(request), Data("{\"message\":{\"content\":\"\"},\"done\":true}\n".utf8))
        }
        _ = try await makeClient().reply(to: "x")
        XCTAssertNil(body["tools"])
    }

    /// Real tool call against a running Ollama; run with JARVIS_LIVE_OLLAMA=1.
    func testLiveToolCall() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_OLLAMA"] != nil)
        let events = try await collect(OllamaClient(model: "gpt-oss:20b"), "Ouvre l'application Notes.", tools: [openAppTool])
        print("LIVE TOOL EVENTS: \(events)")
        XCTAssertTrue(events.contains { if case .toolCall(let n, _) = $0 { n == "open_app" } else { false } })
    }

    func testHTTPErrorIsReported() async {
        MockURLProtocol.handler = { request in (self.response(request, status: 404), Data()) }
        do {
            _ = try await makeClient().reply(to: "x")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? OllamaError, .httpStatus(404))
        }
    }

    func testOllamaDownGivesClearError() async {
        MockURLProtocol.handler = { _ in throw URLError(.cannotConnectToHost) }
        do {
            _ = try await makeClient().reply(to: "x")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? OllamaError, .unreachable)
            XCTAssertTrue(error.localizedDescription.contains("Ollama"))
        }
    }

    /// Real call to a running Ollama; run with JARVIS_LIVE_OLLAMA=1.
    func testLiveReply() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_OLLAMA"] != nil)
        let reply = try await OllamaClient(model: "gpt-oss:20b").reply(to: "Dis bonjour en une phrase.")
        print("LIVE REPLY: \(reply)")
        XCTAssertFalse(reply.isEmpty)
    }

    func testRealUnreachablePort() async {
        let client = OllamaClient(baseURL: URL(string: "http://localhost:1")!, model: "x")
        do {
            _ = try await client.reply(to: "x")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? OllamaError, .unreachable)
        }
    }
}
