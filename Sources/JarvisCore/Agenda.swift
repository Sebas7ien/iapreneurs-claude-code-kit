import EventKit
import Foundation

public struct AgendaEvent: Sendable, Equatable {
    public let title: String
    public let start: Date
    public let isAllDay: Bool
    public init(title: String, start: Date, isAllDay: Bool) {
        self.title = title
        self.start = start
        self.isAllDay = isAllDay
    }
}

public struct AgendaReminder: Sendable, Equatable {
    public let title: String
    /// Due date; nil when the reminder has none.
    public let due: Date?
    public let isOverdue: Bool
    public init(title: String, due: Date?, isOverdue: Bool) {
        self.title = title
        self.due = due
        self.isOverdue = isOverdue
    }
}

public enum AgendaError: Error, Equatable {
    case accessDenied(calendars: Bool, reminders: Bool)
}

public protocol AgendaSource: Sendable {
    func today() async throws -> (events: [AgendaEvent], reminders: [AgendaReminder])
}

/// Source of calendar events within a date range (calendar access only, no reminders).
public protocol UpcomingEventsSource: Sendable {
    func events(from start: Date, to end: Date) async throws -> [AgendaEvent]
}

/// Builds the spoken summary of the day.
public struct AgendaFormatter: Sendable {
    private let language: String
    private let timeZone: TimeZone

    public init(language: String, timeZone: TimeZone = .current) {
        self.language = language
        self.timeZone = timeZone
    }

    private var fr: Bool { language == "fr" }

    public func summary(events: [AgendaEvent], reminders: [AgendaReminder]) -> String {
        let events = events.sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
        var parts: [String] = []

        switch events.count {
        case 0: parts.append(fr ? "Tu n'as aucun événement aujourd'hui." : "You have no events today.")
        case 1: parts.append((fr ? "Tu as un événement aujourd'hui : " : "You have one event today: ") + describe(events[0]) + ".")
        default:
            parts.append((fr ? "Tu as \(events.count) événements aujourd'hui : " : "You have \(events.count) events today: ")
                + events.map(describe).joined(separator: "; ") + ".")
        }

        let overdue = reminders.filter(\.isOverdue)
        let dueToday = reminders.filter { !$0.isOverdue }
        if !dueToday.isEmpty {
            parts.append((fr ? "Rappels du jour : " : "Reminders due today: ") + dueToday.map(\.title).joined(separator: ", ") + ".")
        }
        if !overdue.isEmpty {
            parts.append((fr ? "En retard : " : "Overdue: ") + overdue.map(\.title).joined(separator: ", ") + ".")
        }
        if reminders.isEmpty { parts.append(fr ? "Aucun rappel en attente." : "No pending reminders.") }
        return parts.joined(separator: " ")
    }

    /// Picks the first timed event starting after `now` and within `days` days; all-day events are not appointments.
    public static func nextEvent(in events: [AgendaEvent], after now: Date, withinDays days: Int = 7) -> AgendaEvent? {
        let limit = now.addingTimeInterval(TimeInterval(days * 86400))
        return events
            .filter { !$0.isAllDay && $0.start > now && $0.start <= limit }
            .min { $0.start < $1.start }
    }

    /// Spoken sentence for the next appointment, or a dedicated sentence when there is none.
    public func nextEventSentence(_ event: AgendaEvent?, now: Date, days: Int = 7) -> String {
        guard let event else {
            return fr ? "Tu n'as aucun rendez-vous dans les \(days) prochains jours."
                      : "You have no appointments in the next \(days) days."
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let locale = Locale(identifier: fr ? "fr_FR" : "en_US")
        let day: String
        if calendar.isDate(event.start, inSameDayAs: now) {
            day = fr ? "aujourd'hui" : "today"
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(event.start, inSameDayAs: tomorrow) {
            day = fr ? "demain" : "tomorrow"
        } else {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = timeZone
            formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
            day = formatter.string(from: event.start)
        }
        let time = DateFormatter()
        time.locale = locale
        time.timeZone = timeZone
        time.dateStyle = .none
        time.timeStyle = .short
        let hour = time.string(from: event.start)
        return fr ? "Ton prochain rendez-vous : \(event.title), \(day) à \(hour)."
                  : "Your next appointment: \(event.title), \(day) at \(hour)."
    }

    private func describe(_ event: AgendaEvent) -> String {
        if event.isAllDay { return fr ? "\(event.title), toute la journée" : "\(event.title), all day" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: fr ? "fr_FR" : "en_US")
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        let time = formatter.string(from: event.start)
        return fr ? "\(event.title) à \(time)" : "\(event.title) at \(time)"
    }

    public func deniedMessage(calendars: Bool, reminders: Bool) -> String {
        switch (calendars, reminders) {
        case (true, true):
            return fr ? "Je n'ai pas accès à tes calendriers ni à tes rappels. Autorise Jarvis dans Réglages Système, Confidentialité et sécurité."
                      : "I can't access your calendars or reminders. Allow Jarvis in System Settings, Privacy & Security."
        case (true, false):
            return fr ? "Je n'ai pas accès à tes calendriers. Autorise Jarvis dans Réglages Système, Confidentialité et sécurité."
                      : "I can't access your calendars. Allow Jarvis in System Settings, Privacy & Security."
        default:
            return fr ? "Je n'ai pas accès à tes rappels. Autorise Jarvis dans Réglages Système, Confidentialité et sécurité."
                      : "I can't access your reminders. Allow Jarvis in System Settings, Privacy & Security."
        }
    }
}

public struct TodayAgendaAction: Action {
    public let name = "today_agenda"
    public let description = "Read the user's agenda for today: calendar events plus reminders that are due or overdue."
    public let parameters: JSONValue = .object(["type": .string("object"), "properties": .object([:])])

    private let source: any AgendaSource

    public init(source: any AgendaSource = EventKitAgendaSource()) {
        self.source = source
    }

    public func run(arguments: [String: JSONValue], language: String) async throws -> String {
        let formatter = AgendaFormatter(language: language)
        do {
            let day = try await source.today()
            return formatter.summary(events: day.events, reminders: day.reminders)
        } catch AgendaError.accessDenied(let calendars, let reminders) {
            throw ActionError(formatter.deniedMessage(calendars: calendars, reminders: reminders))
        }
    }
}

/// Sister of `today_agenda`: reads the next appointment within the coming 7 days.
public struct NextEventAction: Action {
    public let name = "next_event"
    public let description = "Read the user's next upcoming calendar appointment within the next 7 days."
    public let parameters: JSONValue = .object(["type": .string("object"), "properties": .object([:])])

    private let source: any UpcomingEventsSource
    private let now: @Sendable () -> Date

    public init(source: any UpcomingEventsSource = EventKitAgendaSource(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.source = source
        self.now = now
    }

    public func run(arguments: [String: JSONValue], language: String) async throws -> String {
        let formatter = AgendaFormatter(language: language)
        let current = now()
        do {
            let events = try await source.events(from: current, to: current.addingTimeInterval(7 * 86400))
            return formatter.nextEventSentence(AgendaFormatter.nextEvent(in: events, after: current), now: current)
        } catch AgendaError.accessDenied(let calendars, let reminders) {
            throw ActionError(formatter.deniedMessage(calendars: calendars, reminders: reminders))
        }
    }
}

/// Reads today's events and due/overdue reminders from EventKit (asks for permission on first use).
public final class EventKitAgendaSource: AgendaSource, UpcomingEventsSource, @unchecked Sendable {
    private let store = EKEventStore()

    public init() {}

    private static func request(_ label: String, _ ask: () async throws -> Bool) async -> Bool {
        do {
            let granted = try await ask()
            print("agenda: \(label) access granted=\(granted)")
            return granted
        } catch {
            print("agenda: \(label) access request failed: \(error)")
            return false
        }
    }

    public func events(from start: Date, to end: Date) async throws -> [AgendaEvent] {
        guard await Self.request("calendars", { try await store.requestFullAccessToEvents() }) else {
            throw AgendaError.accessDenied(calendars: true, reminders: false)
        }
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .map { AgendaEvent(title: $0.title ?? "", start: $0.startDate, isAllDay: $0.isAllDay) }
    }

    public func today() async throws -> (events: [AgendaEvent], reminders: [AgendaReminder]) {
        print("agenda: status before request: calendars=\(EKEventStore.authorizationStatus(for: .event).rawValue) reminders=\(EKEventStore.authorizationStatus(for: .reminder).rawValue)")
        let calendarsOK = await Self.request("calendars") { try await store.requestFullAccessToEvents() }
        let remindersOK = await Self.request("reminders") { try await store.requestFullAccessToReminders() }
        if !calendarsOK && !remindersOK { throw AgendaError.accessDenied(calendars: true, reminders: true) }
        if !calendarsOK { throw AgendaError.accessDenied(calendars: true, reminders: false) }
        if !remindersOK { throw AgendaError.accessDenied(calendars: false, reminders: true) }

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        let events = store.events(matching: store.predicateForEvents(withStart: startOfDay, end: endOfDay, calendars: nil))
            .map { AgendaEvent(title: $0.title ?? "", start: $0.startDate, isAllDay: $0.isAllDay) }

        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: endOfDay, calendars: nil)
        let reminders: [AgendaReminder] = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { found in
                let items = (found ?? []).compactMap { reminder -> AgendaReminder? in
                    guard let comps = reminder.dueDateComponents, let due = calendar.date(from: comps) else { return nil }
                    return AgendaReminder(title: reminder.title ?? "", due: due, isOverdue: due < startOfDay)
                }
                continuation.resume(returning: items.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) })
            }
        }
        return (events, reminders)
    }
}
