import Foundation

/// User choices made from the menu: English level and the system voice used for each language.
public enum PracticeSettings {
    public static let levelKey = "englishLevel"
    public static let defaultLevel = EnglishLevel.b1

    public static func level(defaults: UserDefaults = .standard) -> EnglishLevel {
        defaults.string(forKey: levelKey).flatMap(EnglishLevel.init(rawValue:)) ?? defaultLevel
    }

    public static func voiceKey(language: String) -> String { "voice.\(language)" }

    /// Voice used until the user picks one: Aurélie (Enhanced) for French, since `VoiceSelector`
    /// would otherwise take Audrey at equal quality.
    public static let defaultVoiceIdentifiers = ["fr": "com.apple.voice.enhanced.fr-FR.Aurelie"]

    /// Identifier of the voice chosen for `language` (`fr` / `en`); nil means "best available".
    /// An unset choice falls back on `defaultVoiceIdentifiers`; an explicit empty one means "automatic".
    public static func voiceIdentifier(language: String, defaults: UserDefaults = .standard) -> String? {
        guard let stored = defaults.string(forKey: voiceKey(language: language)) else {
            return defaultVoiceIdentifiers[language]
        }
        return stored.isEmpty ? nil : stored
    }
}
