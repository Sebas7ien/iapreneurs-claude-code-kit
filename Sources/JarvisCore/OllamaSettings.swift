import Foundation

public enum OllamaSettings {
    public static let modelKey = "ollamaModel"
    public static let defaultModel = "gpt-oss:20b"

    public static func model(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: modelKey) ?? defaultModel
    }
}
