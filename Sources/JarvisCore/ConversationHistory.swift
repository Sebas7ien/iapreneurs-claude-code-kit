import Foundation

/// Sliding window of the latest exchanges, kept in RAM only and dropped after a period of inactivity.
public struct ConversationHistory: Sendable {
    public let maxTurns: Int
    public let idleTimeout: TimeInterval
    private let now: @Sendable () -> Date
    private var turns: [(user: String, assistant: String)] = []
    private var lastActivity: Date?

    public init(
        maxTurns: Int = 10,
        idleTimeout: TimeInterval = 5 * 60,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.maxTurns = maxTurns
        self.idleTimeout = idleTimeout
        self.now = now
    }

    /// Past exchanges as chat messages, oldest first; empty once the conversation has been idle too long.
    public mutating func messages() -> [ChatMessage] {
        expireIfIdle()
        return turns.flatMap { [ChatMessage(role: "user", content: $0.user), ChatMessage(role: "assistant", content: $0.assistant)] }
    }

    public mutating func record(user: String, assistant: String) {
        expireIfIdle()
        turns.append((user, assistant))
        if turns.count > maxTurns { turns.removeFirst(turns.count - maxTurns) }
        lastActivity = now()
    }

    public mutating func clear() {
        turns = []
        lastActivity = nil
    }

    private mutating func expireIfIdle() {
        if let last = lastActivity, now().timeIntervalSince(last) > idleTimeout { clear() }
    }
}
