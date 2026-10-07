import XCTest
@testable import JarvisCore

final class OllamaSettingsTests: XCTestCase {
    func testDefaultModelWhenUnset() {
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        XCTAssertEqual(OllamaSettings.model(defaults: defaults), "gpt-oss:20b")
    }

    func testConfiguredModelOverridesDefault() {
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        defaults.set("llama3.1:8b", forKey: "ollamaModel")
        XCTAssertEqual(OllamaSettings.model(defaults: defaults), "llama3.1:8b")
    }
}

final class OllamaModelListTests: XCTestCase {
    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    func testParsesTagsAndSortsNames() {
        let json = #"{"models":[{"name":"qwen3:8b","size":1},{"name":"gpt-oss:20b"},{"name":"llama3.1:8b"}]}"#
        XCTAssertEqual(OllamaSettings.parseModels(from: Data(json.utf8)), ["gpt-oss:20b", "llama3.1:8b", "qwen3:8b"])
    }

    func testUnreadableBodyGivesNoModels() {
        XCTAssertTrue(OllamaSettings.parseModels(from: Data("nope".utf8)).isEmpty)
    }

    func testInstalledModelsReadsApiTags() async {
        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/api/tags")
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"models":[{"name":"b"},{"name":"a"}]}"#.utf8))
        }
        let models = await OllamaSettings.installedModels(session: session())
        XCTAssertEqual(models, ["a", "b"])
    }

    func testFallsBackOnDefaultModelWhenOllamaIsOff() async {
        MockURLProtocol.handler = { _ in throw URLError(.cannotConnectToHost) }
        let models = await OllamaSettings.installedModels(session: session())
        XCTAssertEqual(models, [OllamaSettings.defaultModel])
    }

    func testFallsBackOnDefaultModelWhenNoneInstalled() async {
        MockURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(#"{"models":[]}"#.utf8))
        }
        let models = await OllamaSettings.installedModels(session: session())
        XCTAssertEqual(models, [OllamaSettings.defaultModel])
    }
}
