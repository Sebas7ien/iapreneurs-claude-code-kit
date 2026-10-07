import Foundation

/// Restricts Whisper's detected language to `fr`/`en`, falling back on the
/// previous language when detection is unsure or outside the supported set.
public struct LanguageResolver: Sendable {
    public static let supported: Set<String> = ["fr", "en"]

    public let minConfidence: Float
    public private(set) var previous: String?

    public init(minConfidence: Float = 0.6) {
        self.minConfidence = minConfidence
    }

    public mutating func resolve(language: String, confidence: Float) -> String {
        let isSupported = Self.supported.contains(language)
        let resolved: String
        if isSupported && (confidence >= minConfidence || previous == nil) {
            resolved = language
        } else {
            resolved = previous ?? "fr"
        }
        previous = resolved
        return resolved
    }
}
