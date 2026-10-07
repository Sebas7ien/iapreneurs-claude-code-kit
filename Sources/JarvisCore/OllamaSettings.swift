import Foundation

public enum OllamaSettings {
    public static let modelKey = "ollamaModel"
    public static let defaultModel = "gpt-oss:20b"

    public static func model(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: modelKey) ?? defaultModel
    }

    /// Model names from the body of `GET /api/tags`, sorted; empty when the body is unreadable.
    public static func parseModels(from data: Data) -> [String] {
        struct Tags: Decodable {
            struct Model: Decodable { let name: String }
            let models: [Model]
        }
        guard let tags = try? JSONDecoder().decode(Tags.self, from: data) else { return [] }
        return tags.models.map(\.name).sorted()
    }

    /// Installed Ollama models; falls back on the default model when Ollama is off or has none.
    public static func installedModels(
        baseURL: URL = URL(string: "http://localhost:11434")!,
        session: URLSession = .shared
    ) async -> [String] {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/tags"))
        request.timeoutInterval = 2
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return [defaultModel] }
        let models = parseModels(from: data)
        return models.isEmpty ? [defaultModel] : models
    }
}
