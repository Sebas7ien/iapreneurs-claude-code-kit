import Foundation

public struct ChatMessage: Codable, Sendable, Equatable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

/// Minimal JSON tree, used for tool schemas and tool-call arguments.
public enum JSONValue: Codable, Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }

    public var stringValue: String? {
        if case .string(let v) = self { return v }
        return nil
    }
}

/// A function the model may call (Ollama / OpenAI tool format).
public struct ToolDefinition: Sendable, Equatable {
    public let name: String
    public let description: String
    /// JSON Schema of the arguments object.
    public let parameters: JSONValue

    public init(name: String, description: String, parameters: JSONValue) {
        self.name = name
        self.description = description
        self.parameters = parameters
    }
}

public enum ChatEvent: Sendable, Equatable {
    case text(String)
    case toolCall(name: String, arguments: [String: JSONValue])
}

public enum OllamaError: Error, Equatable, LocalizedError {
    case unreachable
    case httpStatus(Int)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .unreachable: "Ollama ne répond pas sur localhost:11434. Lance l'app Ollama ou `ollama serve`."
        case .httpStatus(let code): "Ollama a répondu avec le statut HTTP \(code)."
        case .invalidResponse: "Réponse Ollama illisible."
        }
    }
}

/// Streaming client for Ollama's `POST /api/chat`.
public struct OllamaClient: Sendable {
    public static let systemPrompt =
        "Réponds dans la langue de l'utilisateur (français ou anglais), de façon courte et orale, "
        + "sans markdown ni listes. "
        + "Si l'utilisateur demande d'ouvrir une application ou son agenda du jour, appelle l'outil correspondant. "
        + "Si la question porte sur des faits récents, l'actualité, la météo, des prix, des résultats ou tout ce qui se cherche sur le web, "
        + "appelle web_search avec une requête autonome. "
        + "Pour l'heure ou la date, appelle current_time. "
        + "Si l'utilisateur demande de retenir ou de mémoriser quelque chose, appelle remember ; s'il demande d'oublier quelque chose, appelle forget. "
        + "Pour la conversation, les explications et les connaissances générales, réponds directement, sans outil."

    public let baseURL: URL
    public let model: String
    /// Reasoning effort for thinking models such as gpt-oss ("low" keeps the first token fast); nil to omit.
    public let think: String?
    private let session: URLSession

    public init(
        baseURL: URL = URL(string: "http://localhost:11434")!,
        model: String,
        think: String? = "low",
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.model = model
        self.think = think
        self.session = session
    }

    /// Streams the assistant's reply, one content fragment at a time (no tools).
    public func stream(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        let events = events(messages: messages, tools: [])
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in events {
                        if case .text(let fragment) = event { continuation.yield(fragment) }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Streams text fragments and tool calls; with `tools` empty, behaves as plain conversation.
    /// `system` overrides the default system prompt (e.g. for practice mode).
    public func events(
        messages: [ChatMessage], tools: [ToolDefinition], system: String = OllamaClient.systemPrompt
    ) -> AsyncThrowingStream<ChatEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: baseURL.appendingPathComponent("api/chat"))
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.httpBody = try JSONEncoder().encode(
                        RequestBody(
                            model: model, think: think,
                            messages: [ChatMessage(role: "system", content: system)] + messages,
                            tools: tools.isEmpty ? nil : tools.map(WireTool.init)
                        )
                    )
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw OllamaError.invalidResponse }
                    guard http.statusCode == 200 else { throw OllamaError.httpStatus(http.statusCode) }
                    for try await line in bytes.lines where !line.isEmpty {
                        guard let chunk = try? JSONDecoder().decode(ResponseChunk.self, from: Data(line.utf8)) else {
                            throw OllamaError.invalidResponse
                        }
                        if let content = chunk.message?.content, !content.isEmpty {
                            continuation.yield(.text(content))
                        }
                        for call in chunk.message?.tool_calls ?? [] {
                            continuation.yield(.toolCall(name: call.function.name, arguments: call.function.arguments ?? [:]))
                        }
                        if chunk.done { break }
                    }
                    continuation.finish()
                } catch let error as URLError where Self.isConnectionFailure(error) {
                    continuation.finish(throwing: OllamaError.unreachable)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func reply(to prompt: String) async throws -> String {
        var text = ""
        for try await fragment in stream(messages: [ChatMessage(role: "user", content: prompt)]) {
            text += fragment
        }
        return text
    }

    private static func isConnectionFailure(_ error: URLError) -> Bool {
        [.cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .timedOut, .notConnectedToInternet]
            .contains(error.code)
    }

    private struct RequestBody: Encodable {
        let model: String
        let think: String?
        let messages: [ChatMessage]
        let tools: [WireTool]?
        let stream = true
        let keep_alive = "30m"  // keep the model in memory between turns (default unloads after 5 min)
    }

    private struct WireTool: Encodable {
        struct Function: Encodable { let name: String; let description: String; let parameters: JSONValue }
        let type = "function"
        let function: Function
        init(_ tool: ToolDefinition) {
            function = Function(name: tool.name, description: tool.description, parameters: tool.parameters)
        }
    }

    private struct ResponseChunk: Decodable {
        struct ToolCall: Decodable {
            struct Function: Decodable { let name: String; let arguments: [String: JSONValue]? }
            let function: Function
        }
        struct Message: Decodable { let content: String?; let tool_calls: [ToolCall]? }
        let message: Message?
        let done: Bool
    }
}
