import Foundation

/// After Jarvis answers, the next utterances count as commands without the wake word until the window closes.
public struct FollowUpWindow: Sendable {
    public let duration: TimeInterval
    private var deadline: Date?

    public init(duration: TimeInterval = 60) {
        self.duration = duration
    }

    /// Opens (or restarts) the window; call it once the answer has been spoken.
    public mutating func open(at now: Date = Date()) {
        deadline = now.addingTimeInterval(duration)
    }

    public mutating func close() {
        deadline = nil
    }

    public func isOpen(at now: Date = Date()) -> Bool {
        deadline.map { now < $0 } ?? false
    }
}
