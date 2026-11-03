import Foundation

/// Detects the wake phrase "Hey Jarvis" in a transcript, tolerating Whisper's usual misspellings.
/// "Jarvis" alone does not trigger: it must follow a greeting, otherwise mentions of the name false-trigger.
public struct WakeWordMatcher: Sendable {
    public struct Match: Sendable, Equatable {
        /// What was said after the wake word (may be empty).
        public let command: String
    }

    private static let wakeWord = "jarvis"
    private static let aliases: Set<String> = ["gervais", "djarvis", "jarvice", "jarvisse", "jarvès", "charisse", "jermis"]
    /// Greetings observed in front of the wake word in docs/plans/phase-6-bench.md ("Et Jarvis" is a Whisper variant of "Hey Jarvis").
    private static let greetings: Set<String> = ["hey", "hé", "he", "et"]
    /// The greeting + wake word must appear within the first words ("Hey Jarvis, ...").
    private static let maxLeadingWords = 3

    public init() {}

    public func match(_ transcript: String) -> Match? {
        let words = transcript.split(whereSeparator: \.isWhitespace).map(String.init)
        for (index, word) in words.prefix(Self.maxLeadingWords).enumerated()
        where index > 0 && Self.greetings.contains(Self.normalize(words[index - 1])) && Self.isWakeWord(word) {
            let rest = words[(index + 1)...].joined(separator: " ")
            let separators = CharacterSet(charactersIn: " ,;:.!?…-—")
            let command = String(rest.unicodeScalars.drop(while: separators.contains))
            return Match(command: command)
        }
        return nil
    }

    private static func isWakeWord(_ raw: String) -> Bool {
        let word = normalize(raw)
        if aliases.contains(word) || word == wakeWord { return true }
        guard word.count >= 5 else { return false }
        let distance = editDistance(word, wakeWord)
        // "Chervis", "Charvis"... : up to three letters off is accepted only when the "rvis" core survives.
        return distance <= 1 || (distance <= 3 && word.contains("rvis"))
    }

    private static func normalize(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .filter { $0.isLetter }
    }

    private static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        var previous = Array(0...b.count)
        for i in 1...max(a.count, 1) where !a.isEmpty {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            previous = current
        }
        return previous[b.count]
    }
}
