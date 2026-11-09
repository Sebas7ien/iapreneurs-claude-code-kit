import Foundation

/// Decides what each transcribed utterance means: ignored, a bare wake word, or a command to run.
/// Combines the wake word matcher with the follow-up window (commands without "Hey Jarvis" for a while after an answer).
public struct WakeRouter: Sendable {
    public enum Decision: Sendable, Equatable {
        case ignore
        /// "Hey Jarvis" alone: the next utterance is the command.
        case awaitCommand
        case command(String)
    }

    private let matcher = WakeWordMatcher()
    private var window: FollowUpWindow
    private var awaitingCommand = false

    public init(window: FollowUpWindow = FollowUpWindow()) {
        self.window = window
    }

    public mutating func route(_ transcript: String, at now: Date = Date()) -> Decision {
        if awaitingCommand {
            awaitingCommand = false
            return decide(command: transcript)
        }
        if let match = matcher.match(transcript) {
            return decide(command: match.command)
        }
        guard window.isOpen(at: now), Self.hasContent(transcript) else { return .ignore }
        return .command(transcript)
    }

    /// Call once a turn has been answered and spoken: restarts the follow-up window.
    public mutating func turnSucceeded(at now: Date = Date()) {
        window.open(at: now)
    }

    private mutating func decide(command: String) -> Decision {
        guard !command.isEmpty else {
            awaitingCommand = true
            return .awaitCommand
        }
        return .command(command)
    }

    /// Whisper hallucinates empty or punctuation-only text on silence; that must never run as a command.
    private static func hasContent(_ text: String) -> Bool {
        text.contains { $0.isLetter || $0.isNumber }
    }
}
