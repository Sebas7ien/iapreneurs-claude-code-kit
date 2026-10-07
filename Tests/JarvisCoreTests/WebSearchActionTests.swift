import XCTest
@testable import JarvisCore

final class WebSearchActionTests: XCTestCase {
    private func makeAction(key: String?) -> WebSearchAction {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let secrets = InMemorySecretStore(key.map { [KeychainSecretStore.openRouterAccount: $0] } ?? [:])
        return WebSearchAction(secrets: secrets, session: URLSession(configuration: config))
    }

    private func stub(status: Int, content: String = "") {
        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            let json = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": content]]]])
            return (response, json)
        }
    }

    func testDoesNotRequireConfirmation() {
        XCTAssertFalse(makeAction(key: nil).requiresConfirmation)
        XCTAssertEqual(makeAction(key: nil).name, "web_search")
    }

    func testMissingKeyTellsUserWhereToSetIt() async {
        let registry = ActionRegistry([makeAction(key: nil)])
        let fr = await registry.execute(name: "web_search", arguments: ["query": .string("météo")], language: "fr")
        let en = await registry.execute(name: "web_search", arguments: ["query": .string("weather")], language: "en")
        XCTAssertEqual(fr, "Configure la clé OpenRouter dans le menu.")
        XCTAssertEqual(en, "Set the OpenRouter key in the menu.")
    }

    func testSuccessIsCleanedForSpeech() async throws {
        stub(status: 200, content: "## Météo\n- **Paris** : 18 °C [1] selon [Météo France](https://meteofrance.fr) et https://example.com/x [2].")
        let text = try await makeAction(key: "k").run(arguments: ["query": .string("météo Paris")], language: "fr")
        XCTAssertEqual(text, "Météo Paris: 18 °C selon Météo France et.")
    }

    func testInvalidKeyBecomesSpokenMessage() async {
        stub(status: 401)
        let registry = ActionRegistry([makeAction(key: "bad")])
        let result = await registry.execute(name: "web_search", arguments: ["query": .string("q")], language: "en")
        XCTAssertEqual(result, "OpenRouter rejected my key. Check it in the menu.")
        XCTAssertFalse(result.contains("bad"))
    }

    func testEmptyQueryAsksForOne() async {
        let registry = ActionRegistry([makeAction(key: "k")])
        for args: [String: JSONValue] in [[:], ["query": .string("   ")]] {
            let result = await registry.execute(name: "web_search", arguments: args, language: "fr")
            XCTAssertEqual(result, "Que veux-tu que je cherche ?")
        }
    }
}
