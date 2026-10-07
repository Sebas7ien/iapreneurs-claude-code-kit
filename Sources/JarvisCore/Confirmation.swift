import Foundation

public enum YesNo: Sendable, Equatable {
    case yes, no, ambiguous
}

/// Classifies a short spoken answer. Anything that is not clearly "yes" must never run an action.
public struct YesNoParser: Sendable {
    private static let yes: Set<String> = ["oui", "ouais", "yes", "yeah", "yep", "yup", "ok", "okay", "d'accord", "daccord", "affirmatif"]
    private static let yesPhrases = ["vas y", "go ahead", "go for it", "fais le", "do it"]
    private static let no: Set<String> = ["non", "no", "nope", "annule", "annuler", "cancel", "stop", "nan"]

    public init() {}

    public func parse(_ text: String) -> YesNo {
        let normalized = AppResolver.normalize(text)
        let words = Set(normalized.split(separator: " ").map(String.init))
        let isYes = !words.isDisjoint(with: Self.yes) || Self.yesPhrases.contains { normalized.contains($0) }
        let isNo = !words.isDisjoint(with: Self.no)
        switch (isYes, isNo) {
        case (true, false): return .yes
        case (false, true): return .no
        default: return .ambiguous
        }
    }
}

/// Asks a spoken yes/no question and returns true only on a clear "yes".
public struct ConfirmationGate: Sendable {
    public typealias Speak = @Sendable (String) async -> Void
    /// Records and transcribes one utterance; nil if nothing was heard.
    public typealias Listen = @Sendable () async -> String?

    private let speak: Speak
    private let listen: Listen
    private let timeout: Duration
    private let parser = YesNoParser()

    public init(timeout: Duration = .seconds(8), speak: @escaping Speak, listen: @escaping Listen) {
        self.timeout = timeout
        self.speak = speak
        self.listen = listen
    }

    public func confirm(_ question: String) async -> Bool {
        await speak(question)
        let timeout = timeout
        let listen = listen
        let answer: String? = await withTaskGroup(of: String?.self) { group in
            group.addTask { await listen() }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let answer else { return false }
        return parser.parse(answer) == .yes
    }
}
