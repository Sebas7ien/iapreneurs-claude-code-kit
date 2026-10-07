public enum AssistantState: String, Sendable, CaseIterable {
    case idle
    case listening
    case thinking
    case speaking

    /// Valid transitions: idle → listening → thinking → speaking → idle,
    /// plus an abort back to idle from any active state.
    public func canTransition(to next: AssistantState) -> Bool {
        switch (self, next) {
        case (.idle, .listening),
             (.listening, .thinking),
             (.thinking, .speaking),
             (.listening, .idle),
             (.thinking, .idle),
             (.speaking, .idle):
            return true
        default:
            return false
        }
    }
}

public struct AssistantStateMachine: Sendable {
    public private(set) var state: AssistantState = .idle

    public init() {}

    /// Applies the transition if valid; returns whether it was applied.
    @discardableResult
    public mutating func transition(to next: AssistantState) -> Bool {
        guard state.canTransition(to: next) else { return false }
        state = next
        return true
    }
}
