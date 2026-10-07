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
