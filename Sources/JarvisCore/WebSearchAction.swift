import Foundation

/// Asks Perplexity Sonar (via OpenRouter) a question the local model can't answer. Only the query text leaves the Mac.
public struct WebSearchAction: Action {
    public let name = "web_search"
    public let description =
        "Search the web for recent facts, news, prices, weather, sports results or anything the model may not know. "
        + "Pass a self-contained search query."
    public let parameters: JSONValue = .object([
        "type": .string("object"),
        "properties": .object(["query": .object(["type": .string("string"), "description": .string("Self-contained web search query")])]),
        "required": .array([.string("query")]),
    ])

    private let secrets: any SecretStore
    private let session: URLSession

    public init(secrets: any SecretStore = KeychainSecretStore(), session: URLSession = .shared) {
        self.secrets = secrets
        self.session = session
    }

    public func run(arguments: [String: JSONValue], language: String) async throws -> String {
        let fr = language == "fr"
        guard let query = arguments["query"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty else {
            throw ActionError(fr ? "Que veux-tu que je cherche ?" : "What should I look up?")
        }
        guard let key = secrets.get(KeychainSecretStore.openRouterAccount), !key.isEmpty else {
            throw ActionError(fr ? "Configure la clé OpenRouter dans le menu." : "Set the OpenRouter key in the menu.")
        }
        do {
            let raw = try await OpenRouterClient(apiKey: key, session: session).search(query: query, language: language)
            let cleaned = Self.clean(raw)
            guard !cleaned.isEmpty else { throw OpenRouterError.invalidResponse }
            return cleaned
        } catch let error as OpenRouterError {
            throw ActionError(Self.spoken(error, fr: fr))
        }
    }

    static func spoken(_ error: OpenRouterError, fr: Bool) -> String {
        switch error {
        case .invalidKey:
            fr ? "OpenRouter refuse ma clé. Vérifie-la dans le menu." : "OpenRouter rejected my key. Check it in the menu."
        case .quotaExceeded:
            fr ? "Le crédit OpenRouter est épuisé ou le quota dépassé." : "The OpenRouter credit is used up or the quota was exceeded."
        case .offline:
            fr ? "Je n'arrive pas à joindre le web, es-tu connecté ?" : "I can't reach the web, are you online?"
        case .httpStatus, .invalidResponse:
            fr ? "La recherche web a échoué." : "The web search failed."
        }
    }

    /// Strips markdown, `[1]` citations and URLs so the answer can be read aloud.
    static func clean(_ text: String) -> String {
        var s = text
        let rules: [(String, String)] = [
            (#"\[(\d+)\]"#, ""),                          // [1] citations
            (#"\[([^\]]+)\]\(https?://[^)]*\)"#, "$1"),   // [text](url) → text
            (#"https?://\S+"#, ""),                       // bare URLs
            (#"(?m)^\s*#{1,6}\s*"#, ""),                  // headings
            (#"(?m)^\s*[-*•]\s+"#, ""),                   // bullets
            (#"[*_`]+"#, ""),                             // emphasis, code
            (#"\s+([.,;:!?])"#, "$1"),                    // space left before punctuation
            (#"\s+"#, " "),
        ]
        for (pattern, template) in rules {
            s = s.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
