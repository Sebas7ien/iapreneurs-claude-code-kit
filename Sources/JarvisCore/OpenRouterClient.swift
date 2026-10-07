import Foundation

public enum OpenRouterError: Error, Equatable, LocalizedError {
    case invalidKey
    case quotaExceeded(Int)
    case offline
    case httpStatus(Int)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidKey: "OpenRouter a refusé la clé API."
        case .quotaExceeded(let code): "OpenRouter : crédit épuisé ou quota dépassé (HTTP \(code))."
        case .offline: "Pas de connexion à OpenRouter."
        case .httpStatus(let code): "OpenRouter a répondu avec le statut HTTP \(code)."
        case .invalidResponse: "Réponse OpenRouter illisible."
        }
    }
}

public struct OpenRouterAnswer: Sendable, Equatable {
    public let text: String
    public let promptTokens: Int?
    public let completionTokens: Int?
    /// Cost in USD reported by OpenRouter's `usage.cost`, when present.
    public let cost: Double?
}

/// Non-streamed client for OpenRouter's `POST /api/v1/chat/completions`, used for Perplexity Sonar web search.
public struct OpenRouterClient: Sendable {
    public static let model = "perplexity/sonar"

    public let baseURL: URL
    private let apiKey: String
    private let session: URLSession

    public init(apiKey: String, baseURL: URL = URL(string: "https://openrouter.ai")!, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.session = session
    }

    static func systemPrompt(language: String) -> String {
        let spoken = language == "fr" ? "français" : "English"
        return "Answer in \(spoken), in one to three short spoken sentences. No markdown, no lists, no citations, no URLs."
    }

    public func search(query: String, language: String) async throws -> String {
        try await answer(query: query, language: language).text
    }

    public func answer(query: String, language: String) async throws -> OpenRouterAnswer {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/v1/chat/completions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(
            RequestBody(model: Self.model, messages: [
                ChatMessage(role: "system", content: Self.systemPrompt(language: language)),
                ChatMessage(role: "user", content: query),
            ])
        )
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw error.code == .cancelled ? error : OpenRouterError.offline
        }
        guard let http = response as? HTTPURLResponse else { throw OpenRouterError.invalidResponse }
        switch http.statusCode {
        case 200: break
        case 401, 403: throw OpenRouterError.invalidKey
        case 402, 429: throw OpenRouterError.quotaExceeded(http.statusCode)
        default: throw OpenRouterError.httpStatus(http.statusCode)
        }
        guard let decoded = try? JSONDecoder().decode(ResponseBody.self, from: data),
              let content = decoded.choices.first?.message.content, !content.isEmpty
        else { throw OpenRouterError.invalidResponse }
        return OpenRouterAnswer(
            text: content, promptTokens: decoded.usage?.prompt_tokens,
            completionTokens: decoded.usage?.completion_tokens, cost: decoded.usage?.cost
        )
    }

    private struct RequestBody: Encodable {
        let model: String
        let messages: [ChatMessage]
    }

    private struct ResponseBody: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        struct Usage: Decodable { let prompt_tokens: Int?; let completion_tokens: Int?; let cost: Double? }
        let choices: [Choice]
        let usage: Usage?
    }
}
