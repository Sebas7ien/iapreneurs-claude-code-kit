import Foundation

public enum PracticeIntent: Sendable, Equatable {
    case start
    case stop
}

public enum EnglishLevel: String, Sendable, CaseIterable {
    case a2 = "A2"
    case b1 = "B1"
    case b2 = "B2"
}

/// Detects the spoken commands that enter or leave English practice mode (French or English).
/// Deterministic on purpose: the LLM never decides the mode.
public enum PracticeCommand {
    public static func detect(_ transcript: String) -> PracticeIntent? {
        let text = normalize(transcript)
        if stopPatterns.contains(where: { matches($0, text) }) { return .stop }
        if startPatterns.contains(where: { matches($0, text) }) { return .start }
        return nil
    }

    /// Spoken confirmation when the mode changes.
    public static func announcement(for intent: PracticeIntent, language: String) -> String {
        switch (intent, language) {
        case (.start, "fr"): "Mode apprentissage activé. On continue en anglais. De quoi veux-tu parler ?"
        case (.start, _): "Practice mode on. Let's talk in English. What would you like to talk about?"
        case (.stop, "fr"): "Mode apprentissage terminé. Je reviens au français et à l'anglais normal."
        case (.stop, _): "Practice mode off. Good work."
        }
    }

    // Patterns run on lowercase, accent-free text where punctuation and apostrophes became spaces.
    private static let stopPatterns = [
        #"\bstop\s+(the\s+|this\s+|our\s+)?(practi\w*|pratice|learning|english)"#,
        #"\b(end|quit|exit|leave|finish)\s+(the\s+|this\s+|our\s+)?(practi\w*|learning)"#,
        #"\b(arrete|arretons|stoppe|quitte|termine|fin)\b.*\b(entrainement|apprentissage|pratique)"#,
        #"\b(entrainement|apprentissage)\b.*\b(termine|fini|stop)"#,
    ]

    private static let startPatterns = [
        #"\bpracti[cs]\w*\b.*\benglish\b"#,
        #"\benglish\b.*\bpracti[cs]\w*"#,
        #"\b(practice|learning)\s+mode\b"#,
        #"\b(pratiqu|entrain|exerc|apprend)\w*\b.*\banglais\b"#,
        #"\bmode\s+(apprentissage|entrainement|pratique)\b"#,
    ]

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func normalize(_ raw: String) -> String {
        let folded = raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let cleaned = folded.map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(cleaned).split(separator: " ").joined(separator: " ")
    }
}

public enum PracticePrompt {
    public static func system(level: EnglishLevel) -> String {
        let style: String
        switch level {
        case .a2: style = "Use very simple words and short present-tense sentences, and speak slowly and clearly."
        case .b1: style = "Use everyday vocabulary and simple past, present and future tenses."
        case .b2: style = "Use natural, varied vocabulary, idioms in moderation and more complex sentences."
        }
        return "You are Jarvis, a friendly English conversation partner for a French speaker who wants to practice. "
            + "Always reply in English, even if the user speaks French, in one to three short spoken sentences, "
            + "with no markdown and no lists. Keep the conversation going with a simple follow-up question. "
            + "The learner's level is CEFR \(level.rawValue). \(style) "
            + "First answer naturally to what the user said. Then, only if their last message contained a clear mistake, "
            + "add exactly one short correction in this form: Small tip: we say \"…\". "
            + "Never correct more than one mistake, never lecture, and say nothing about mistakes when there are none."
    }
}
