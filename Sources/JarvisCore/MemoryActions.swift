import Foundation

/// Stores a short fact the user asked Jarvis to remember.
public struct RememberAction: Action {
    public let name = "remember"
    public let description = """
        Remember a fact the user explicitly asked you to remember (e.g. "remember that my cat is called Misty"). \
        Phrase the fact as a short, self-contained statement that makes sense without the conversation. \
        NEVER memorise passwords, API keys, secrets, tokens, card numbers or any other credential: refuse instead.
        """
    public let parameters: JSONValue = .object([
        "type": .string("object"),
        "properties": .object(["fact": .object([
            "type": .string("string"),
            "description": .string("Short self-contained statement, e.g. \"The user's cat is called Misty\""),
        ])]),
        "required": .array([.string("fact")]),
    ])

    private let store: any MemoryStore

    public init(store: any MemoryStore) {
        self.store = store
    }

    public func run(arguments: [String: JSONValue], language: String) async throws -> String {
        let fr = language == "fr"
        guard let fact = arguments["fact"]?.stringValue else {
            throw ActionError(fr ? "Que dois-je retenir ?" : "What should I remember?")
        }
        do {
            try store.add(fact)
        } catch let error as MemoryError {
            switch error {
            case .empty: throw ActionError(fr ? "Que dois-je retenir ?" : "What should I remember?")
            case .tooLong: throw ActionError(fr ? "C'est trop long à retenir, peux-tu résumer ?" : "That's too long to remember, can you shorten it?")
            case .full: throw ActionError(fr ? "Ma mémoire est pleine, demande-moi d'oublier quelque chose d'abord." : "My memory is full, ask me to forget something first.")
            case .writeFailed: throw ActionError(fr ? "Je n'ai pas réussi à l'enregistrer." : "I couldn't save that.")
            }
        }
        return fr ? "C'est noté." : "Got it."
    }
}

/// Deletes the remembered facts matching a query, after a spoken confirmation.
public struct ForgetAction: Action {
    public let name = "forget"
    public let description = "Forget remembered facts the user asked you to forget. Pass a short keyword or phrase that appears in the fact (e.g. \"cat\")."
    public let parameters: JSONValue = .object([
        "type": .string("object"),
        "properties": .object(["query": .object([
            "type": .string("string"),
            "description": .string("Keyword or phrase contained in the fact(s) to forget"),
        ])]),
        "required": .array([.string("query")]),
    ])
    public var requiresConfirmation: Bool { true }

    private let store: any MemoryStore

    public init(store: any MemoryStore) {
        self.store = store
    }

    public func confirmationPrompt(arguments: [String: JSONValue], language: String) -> String {
        let fr = language == "fr"
        let found = store.matching(arguments["query"]?.stringValue ?? "")
        guard !found.isEmpty else { return fr ? "Tu veux que j'oublie ça ?" : "Do you want me to forget that?" }
        let texts = found.map(\.text).joined(separator: "; ")
        return fr ? "J'oublie « \(texts) » ?" : "Forget \"\(texts)\"?"
    }

    public func run(arguments: [String: JSONValue], language: String) async throws -> String {
        let fr = language == "fr"
        guard let query = arguments["query"]?.stringValue, !query.isEmpty else {
            throw ActionError(fr ? "Que dois-je oublier ?" : "What should I forget?")
        }
        let removed: [MemoryFact]
        do {
            removed = try store.forget(matching: query)
        } catch {
            throw ActionError(fr ? "Je n'ai pas réussi à l'oublier." : "I couldn't forget that.")
        }
        guard !removed.isEmpty else { return fr ? "Je n'ai rien sur ça." : "I have nothing on that." }
        return fr ? "C'est oublié." : "Forgotten."
    }
}
