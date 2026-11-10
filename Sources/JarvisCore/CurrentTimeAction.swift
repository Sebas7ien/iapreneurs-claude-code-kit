import Foundation

/// Tells the current time (Europe/Paris), as a short sentence-free answer meant to be spoken.
public struct CurrentTimeAction: Action {
    public let name = "current_time"
    public let description = "Get the current time. Use it whenever the user asks what time it is (\"quelle heure est-il ?\", \"what time is it?\")."
    public let parameters: JSONValue = .object([
        "type": .string("object"),
        "properties": .object([:]),
    ])

    private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = Date.init) {
        self.now = now
    }

    public func run(arguments: [String: JSONValue], language: String) async throws -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        let parts = calendar.dateComponents([.hour, .minute], from: now())
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0

        guard language == "fr" else {
            return String(format: "%02d:%02d", hour, minute)
        }
        let hourWord = hour <= 1 ? "heure" : "heures"
        let spoken = "\(hour) \(hourWord)"
        return minute == 0 ? spoken : spoken + String(format: " %02d", minute)
    }
}
