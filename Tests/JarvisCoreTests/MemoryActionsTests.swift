import XCTest
@testable import JarvisCore

final class MemoryActionsTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("memactions-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private func store() -> FileMemoryStore { FileMemoryStore(url: dir.appendingPathComponent("memory.json")) }

    func testRememberStoresAndReplies() async throws {
        let s = store()
        let action = RememberAction(store: s)
        let fr = try await action.run(arguments: ["fact": .string("Mon chat s'appelle Misty")], language: "fr")
        XCTAssertEqual(fr, "C'est noté.")
        let en = try await action.run(arguments: ["fact": .string("My dog is Rex")], language: "en")
        XCTAssertEqual(en, "Got it.")
        XCTAssertEqual(s.facts().map(\.text), ["Mon chat s'appelle Misty", "My dog is Rex"])
    }

    func testRememberErrorsAreSpeakable() async {
        let action = RememberAction(store: store())
        let long = String(repeating: "a", count: FileMemoryStore.maxFactLength + 1)
        do {
            _ = try await action.run(arguments: ["fact": .string(long)], language: "fr")
            XCTFail("expected error")
        } catch let e as ActionError {
            XCTAssertTrue(e.message.contains("trop long"))
        } catch { XCTFail("wrong error \(error)") }
        do {
            _ = try await action.run(arguments: ["fact": .string("  ")], language: "en")
            XCTFail("expected error")
        } catch let e as ActionError {
            XCTAssertEqual(e.message, "What should I remember?")
        } catch { XCTFail("wrong error \(error)") }
    }

    func testRememberFull() async throws {
        let s = store()
        for i in 0..<FileMemoryStore.maxFacts { try s.add("fact \(i)") }
        do {
            _ = try await RememberAction(store: s).run(arguments: ["fact": .string("one more")], language: "en")
            XCTFail("expected error")
        } catch let e as ActionError {
            XCTAssertTrue(e.message.contains("full"))
        }
    }

    func testRememberDescriptionForbidsSecrets() {
        let d = RememberAction(store: store()).description.lowercased()
        for word in ["password", "api key", "secret", "token"] { XCTAssertTrue(d.contains(word), word) }
    }

    func testForgetRequiresConfirmationAndPromptCitesFact() throws {
        let s = store()
        try s.add("My cat is called Misty")
        let action = ForgetAction(store: s)
        XCTAssertTrue(action.requiresConfirmation)
        XCTAssertTrue(action.confirmationPrompt(arguments: ["query": .string("cat")], language: "en").contains("My cat is called Misty"))
        XCTAssertTrue(action.confirmationPrompt(arguments: ["query": .string("cat")], language: "fr").contains("My cat is called Misty"))
        XCTAssertFalse(action.confirmationPrompt(arguments: ["query": .string("zzz")], language: "en").isEmpty)
    }

    func testForgetDeletes() async throws {
        let s = store()
        try s.add("My cat is called Misty")
        try s.add("I live in Lyon")
        let action = ForgetAction(store: s)
        let fr = try await action.run(arguments: ["query": .string("cat")], language: "fr")
        XCTAssertEqual(fr, "C'est oublié.")
        XCTAssertEqual(s.facts().map(\.text), ["I live in Lyon"])
        let en = try await action.run(arguments: ["query": .string("Lyon")], language: "en")
        XCTAssertEqual(en, "Forgotten.")
        XCTAssertTrue(s.facts().isEmpty)
    }

    func testForgetNotFound() async throws {
        let action = ForgetAction(store: store())
        let fr = try await action.run(arguments: ["query": .string("nope")], language: "fr")
        XCTAssertEqual(fr, "Je n'ai rien sur ça.")
        let en = try await action.run(arguments: ["query": .string("nope")], language: "en")
        XCTAssertEqual(en, "I have nothing on that.")
    }

    func testDeclinedConfirmationKeepsFact() async throws {
        let s = store()
        try s.add("My cat is called Misty")
        let registry = ActionRegistry([ForgetAction(store: s)])
        let declined = await registry.execute(name: "forget", arguments: ["query": .string("cat")], language: "en", confirm: { _ in false })
        XCTAssertEqual(declined, "Okay, cancelled.")
        XCTAssertEqual(s.facts().count, 1)
        let noConfirm = await registry.execute(name: "forget", arguments: ["query": .string("cat")], language: "en")
        XCTAssertEqual(noConfirm, "Okay, cancelled.")
        XCTAssertEqual(s.facts().count, 1)
        let accepted = await registry.execute(name: "forget", arguments: ["query": .string("cat")], language: "en", confirm: { _ in true })
        XCTAssertEqual(accepted, "Forgotten.")
        XCTAssertTrue(s.facts().isEmpty)
    }
}
