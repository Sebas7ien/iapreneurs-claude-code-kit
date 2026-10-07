import Foundation

/// User choices made from the menu: English level and the system voice used for each language.
public enum PracticeSettings {
    public static let levelKey = "englishLevel"
    public static let defaultLevel = EnglishLevel.b1

    public static func level(defaults: UserDefaults = .standard) -> EnglishLevel {
        defaults.string(forKey: levelKey).flatMap(EnglishLevel.init(rawValue:)) ?? defaultLevel
    }

    public static func voiceKey(language: String) -> String { "voice.\(language)" }

    /// Identifier of the voice chosen for `language` (`fr` / `en`); nil means "best available".
    public static func voiceIdentifier(language: String, defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: voiceKey(language: language)).flatMap { $0.isEmpty ? nil : $0 }
    }
}
