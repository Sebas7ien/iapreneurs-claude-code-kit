import XCTest
@testable import JarvisCore

struct EchoAction: Action {
    let name = "echo"
    let description = "Echo text"
    let parameters: JSONValue = .object(["type": .string("object")])
    func run(arguments: [String: JSONValue], language: String) async throws -> String {
        guard let text = arguments["text"]?.stringValue else { throw ActionError("Il manque le texte.") }
        return text
    }
}

struct BrokenAction: Action {
    struct Boom: LocalizedError { var errorDescription: String? { "boom" } }
    let name = "broken"
    let description = "Always fails"
    let parameters: JSONValue = .object(["type": .string("object")])
    func run(arguments: [String: JSONValue], language: String) async throws -> String { throw Boom() }
}

final class ActionRegistryTests: XCTestCase {
    private let registry = ActionRegistry([EchoAction(), BrokenAction()])

    func testRunsKnownAction() async {
        let out = await registry.execute(name: "echo", arguments: ["text": .string("hi")], language: "en")
        XCTAssertEqual(out, "hi")
    }

    func testUnknownToolGivesReadableMessage() async {
        let fr = await registry.execute(name: "nope", arguments: [:], language: "fr")
        XCTAssertEqual(fr, "Je ne sais pas faire « nope ».")
        let en = await registry.execute(name: "nope", arguments: [:], language: "en")
        XCTAssertTrue(en.contains("nope"))
    }

    func testInvalidArgumentsGiveActionMessage() async {
        let out = await registry.execute(name: "echo", arguments: [:], language: "fr")
        XCTAssertEqual(out, "Il manque le texte.")
    }

    func testUnexpectedErrorIsWrapped() async {
        let out = await registry.execute(name: "broken", arguments: [:], language: "en")
        XCTAssertEqual(out, "That failed: boom")
    }

    func testToolsListedSortedAndDefaultsNoConfirmation() {
        XCTAssertEqual(registry.tools.map(\.name), ["broken", "echo"])
        XCTAssertFalse(EchoAction().requiresConfirmation)
    }
}
