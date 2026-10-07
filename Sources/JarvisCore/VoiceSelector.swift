public struct VoiceCandidate: Sendable, Equatable {
    public let identifier: String
    public let language: String   // BCP-47, e.g. "fr-FR"
    public let quality: Int       // 1 default, 2 enhanced, 3 premium
    public let name: String

    public init(identifier: String, language: String, quality: Int, name: String = "") {
        self.identifier = identifier
        self.language = language
        self.quality = quality
        self.name = name
    }
}

/// Picks the best system voice for a language code (`fr` / `en`).
public enum VoiceSelector {
    private static let noveltyPrefix = "com.apple.speech.synthesis.voice."
    private static let preferredRegions = ["fr-FR", "en-US", "en-GB"]

    /// The voice with `preferred` as identifier when it fits the language, else the best available one.
    public static func select(language: String, from voices: [VoiceCandidate], preferred: String? = nil) -> VoiceCandidate? {
        let ranked = candidates(language: language, from: voices)
        if let preferred, let match = ranked.first(where: { $0.identifier == preferred }) { return match }
        return ranked.first
    }

    /// Voices usable for the language (novelty voices excluded), best first.
    public static func candidates(language: String, from voices: [VoiceCandidate]) -> [VoiceCandidate] {
        voices.filter {
            $0.language.lowercased().hasPrefix(language.lowercased() + "-")
                && !$0.identifier.hasPrefix(noveltyPrefix)
        }.sorted { lhs, rhs in
            if lhs.quality != rhs.quality { return lhs.quality > rhs.quality }
            let lr = regionRank(lhs.language), rr = regionRank(rhs.language)
            if lr != rr { return lr < rr }
            return lhs.identifier < rhs.identifier
        }
    }

    private static func regionRank(_ language: String) -> Int {
        preferredRegions.firstIndex(of: language) ?? preferredRegions.count
    }
}
