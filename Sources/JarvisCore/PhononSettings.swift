import Foundation

/// Phonon (Ollama TTS) is used for English only; French stays on the system voice.
public enum PhononSettings {
    public static let enabledKey = "phononEnabled"
    public static let modelKey = "phononModel"
    public static let englishVoiceKey = "phononEnglishVoice"
    public static let defaultModel = "phonon"
    public static let defaultEnglishVoice = "Elodie-Rose"

    public static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    public static func setEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: enabledKey)
    }

    public static func model(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: modelKey) ?? defaultModel
    }

    public static func englishVoice(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: englishVoiceKey) ?? defaultEnglishVoice
    }
}
