import Foundation

public struct ChatMessage: Codable, Sendable, Equatable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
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
        + "sans markdown ni listes."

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

    /// Streams the assistant's reply, one content fragment at a time.
    public func stream(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: baseURL.appendingPathComponent("api/chat"))
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.httpBody = try JSONEncoder().encode(
                        RequestBody(model: model, think: think, messages: [ChatMessage(role: "system", content: Self.systemPrompt)] + messages)
                    )
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw OllamaError.invalidResponse }
                    guard http.statusCode == 200 else { throw OllamaError.httpStatus(http.statusCode) }
                    for try await line in bytes.lines where !line.isEmpty {
                        guard let chunk = try? JSONDecoder().decode(ResponseChunk.self, from: Data(line.utf8)) else {
                            throw OllamaError.invalidResponse
                        }
                        if let content = chunk.message?.content, !content.isEmpty {
                            continuation.yield(content)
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
        let stream = true
        let keep_alive = "30m"  // keep the model in memory between turns (default unloads after 5 min)
    }

    private struct ResponseChunk: Decodable {
        struct Message: Decodable { let content: String? }
        let message: Message?
        let done: Bool
    }
}
