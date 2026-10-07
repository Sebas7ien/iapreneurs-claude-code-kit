import Foundation

public struct ActionError: Error, LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Something Jarvis can do on the Mac, exposed to the LLM as a tool.
public protocol Action: Sendable {
    var name: String { get }
    var description: String { get }
    /// JSON Schema of the arguments object.
    var parameters: JSONValue { get }
    /// When true, the action only runs after a spoken "yes" (see `ConfirmationGate`).
    var requiresConfirmation: Bool { get }
    /// Short spoken question asked before running a sensitive action.
    func confirmationPrompt(arguments: [String: JSONValue], language: String) -> String
    /// Performs the action and returns the sentence to speak back.
    func run(arguments: [String: JSONValue], language: String) async throws -> String
}

public extension Action {
    var requiresConfirmation: Bool { false }
    func confirmationPrompt(arguments: [String: JSONValue], language: String) -> String {
        language == "fr" ? "Tu confirmes ?" : "Do you confirm?"
    }
}

/// Looks up and executes the model's tool calls. Never throws: failures become speakable messages.
public struct ActionRegistry: Sendable {
    private let actions: [String: any Action]

    public init(_ actions: [any Action]) {
        self.actions = Dictionary(actions.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
    }

    public var tools: [ToolDefinition] {
        actions.values.sorted { $0.name < $1.name }
            .map { ToolDefinition(name: $0.name, description: $0.description, parameters: $0.parameters) }
    }

    public func action(named name: String) -> (any Action)? { actions[name] }

    /// Runs a tool call. A sensitive action runs only if `confirm` is provided and returns true for its question.
    public func execute(
        name: String, arguments: [String: JSONValue], language: String,
        confirm: (@Sendable (String) async -> Bool)? = nil
    ) async -> String {
        guard let action = actions[name] else {
            return language == "fr" ? "Je ne sais pas faire « \(name) »." : "I don't know how to do \"\(name)\"."
        }
        if action.requiresConfirmation {
            let approved = await confirm?(action.confirmationPrompt(arguments: arguments, language: language)) ?? false
            guard approved else { return language == "fr" ? "D'accord, j'annule." : "Okay, cancelled." }
        }
        do {
            return try await action.run(arguments: arguments, language: language)
        } catch let error as ActionError {
            return error.message
        } catch {
            return language == "fr" ? "Je n'ai pas réussi : \(error.localizedDescription)" : "That failed: \(error.localizedDescription)"
        }
    }
}
