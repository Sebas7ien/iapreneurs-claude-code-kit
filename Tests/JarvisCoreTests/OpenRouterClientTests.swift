import XCTest
@testable import JarvisCore

final class OpenRouterClientTests: XCTestCase {
    private static let key = "sk-or-secret-123"

    private func makeClient() -> OpenRouterClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return OpenRouterClient(apiKey: Self.key, session: URLSession(configuration: config))
    }

    private func response(_ request: URLRequest, status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    private func body(of request: URLRequest) -> Data {
        let stream = request.httpBodyStream!
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }

    func testSuccessSendsOnlyModelPromptAndQuery() async throws {
        nonisolated(unsafe) var sentBody: [String: Any] = [:]
        nonisolated(unsafe) var sentAuth: String?
        nonisolated(unsafe) var sentURL: URL?
        MockURLProtocol.handler = { request in
            sentURL = request.url
            sentAuth = request.value(forHTTPHeaderField: "Authorization")
            sentBody = try JSONSerialization.jsonObject(with: self.body(of: request)) as! [String: Any]
            let json = #"{"choices":[{"message":{"content":"Il fait beau."}}],"usage":{"prompt_tokens":20,"completion_tokens":5,"cost":0.0012}}"#
            return (self.response(request, status: 200), Data(json.utf8))
        }
        let answer = try await makeClient().answer(query: "météo à Paris", language: "fr")
        XCTAssertEqual(answer.text, "Il fait beau.")
        XCTAssertEqual(answer.promptTokens, 20)
        XCTAssertEqual(answer.completionTokens, 5)
        XCTAssertEqual(answer.cost, 0.0012)
        XCTAssertEqual(sentURL?.absoluteString, "https://openrouter.ai/api/v1/chat/completions")
        XCTAssertEqual(sentAuth, "Bearer \(Self.key)")

        XCTAssertEqual(Set(sentBody.keys), ["model", "messages"])
        XCTAssertEqual(sentBody["model"] as? String, "perplexity/sonar")
        let messages = sentBody["messages"] as! [[String: String]]
        XCTAssertEqual(messages.map { $0["role"] }, ["system", "user"])
        XCTAssertEqual(messages[1]["content"], "météo à Paris")
        XCTAssertEqual(messages[0]["content"], OpenRouterClient.systemPrompt(language: "fr"))
    }

    func testSearchReturnsText() async throws {
        MockURLProtocol.handler = { request in
            (self.response(request, status: 200), Data(#"{"choices":[{"message":{"content":"Hi"}}]}"#.utf8))
        }
        let text = try await makeClient().search(query: "q", language: "en")
        XCTAssertEqual(text, "Hi")
    }

    func testInvalidKey() async {
        await assertError(status: 401, expected: .invalidKey)
    }

    func testQuotaErrors() async {
        await assertError(status: 402, expected: .quotaExceeded(402))
        await assertError(status: 429, expected: .quotaExceeded(429))
    }

    func testServerErrorAndGarbage() async {
        await assertError(status: 500, expected: .httpStatus(500))
        MockURLProtocol.handler = { request in (self.response(request, status: 200), Data("nope".utf8)) }
        do {
            _ = try await makeClient().search(query: "q", language: "en")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? OpenRouterError, .invalidResponse)
        }
    }

    func testOffline() async {
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        do {
            _ = try await makeClient().search(query: "q", language: "en")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? OpenRouterError, .offline)
            XCTAssertFalse(error.localizedDescription.contains(Self.key))
        }
    }

    private func assertError(status: Int, expected: OpenRouterError, file: StaticString = #filePath, line: UInt = #line) async {
        MockURLProtocol.handler = { request in
            (self.response(request, status: status), Data(#"{"error":{"message":"bad key \#(Self.key)"}}"#.utf8))
        }
        do {
            _ = try await makeClient().search(query: "q", language: "en")
            XCTFail("expected error", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? OpenRouterError, expected, file: file, line: line)
            XCTAssertFalse(error.localizedDescription.isEmpty, file: file, line: line)
            XCTAssertFalse(error.localizedDescription.contains(Self.key), file: file, line: line)
        }
    }
}
