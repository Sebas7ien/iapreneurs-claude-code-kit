import XCTest
@testable import JarvisCore

final class AgendaFormatterTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Date(timeIntervalSince1970: TimeInterval(1_800_000_000 - 1_800_000_000 % 86400 + hour * 3600 + minute * 60))
    }

    func testEmptyDayFrench() {
        let out = AgendaFormatter(language: "fr", timeZone: utc).summary(events: [], reminders: [])
        XCTAssertEqual(out, "Tu n'as aucun événement aujourd'hui. Aucun rappel en attente.")
    }

    func testEmptyDayEnglish() {
        let out = AgendaFormatter(language: "en", timeZone: utc).summary(events: [], reminders: [])
        XCTAssertEqual(out, "You have no events today. No pending reminders.")
    }

    func testSingleEvent() {
        let out = AgendaFormatter(language: "en", timeZone: utc)
            .summary(events: [AgendaEvent(title: "Dentist", start: at(14, 30), isAllDay: false)], reminders: [])
        XCTAssertTrue(out.hasPrefix("You have one event today: Dentist at 2:30"), out)
        XCTAssertTrue(out.contains("PM"), out)
    }

    func testSeveralEventsSortedWithAllDayFirst() {
        let events = [
            AgendaEvent(title: "Déjeuner", start: at(12), isAllDay: false),
            AgendaEvent(title: "Réunion", start: at(9, 30), isAllDay: false),
            AgendaEvent(title: "Anniversaire", start: at(0), isAllDay: true),
        ]
        let out = AgendaFormatter(language: "fr", timeZone: utc).summary(events: events, reminders: [])
        XCTAssertTrue(out.hasPrefix("Tu as 3 événements aujourd'hui : Anniversaire, toute la journée; Réunion à 09:30; Déjeuner à 12:00."), out)
    }

    func testOverdueAndDueToday() {
        let reminders = [
            AgendaReminder(title: "Payer le loyer", due: at(8), isOverdue: true),
            AgendaReminder(title: "Appeler Marie", due: at(17), isOverdue: false),
        ]
        let out = AgendaFormatter(language: "fr", timeZone: utc).summary(events: [], reminders: reminders)
        XCTAssertEqual(out, "Tu n'as aucun événement aujourd'hui. Rappels du jour : Appeler Marie. En retard : Payer le loyer.")
    }

    func testDeniedMessages() {
        let f = AgendaFormatter(language: "fr")
        XCTAssertTrue(f.deniedMessage(calendars: true, reminders: false).contains("calendriers"))
        XCTAssertTrue(f.deniedMessage(calendars: false, reminders: true).contains("rappels"))
        XCTAssertTrue(AgendaFormatter(language: "en").deniedMessage(calendars: true, reminders: true).contains("System Settings"))
    }

    func testActionTurnsDenialIntoSpokenSentence() async {
        struct Denied: AgendaSource {
            func today() async throws -> (events: [AgendaEvent], reminders: [AgendaReminder]) {
                throw AgendaError.accessDenied(calendars: true, reminders: false)
            }
        }
        let out = await ActionRegistry([TodayAgendaAction(source: Denied())]).execute(name: "today_agenda", arguments: [:], language: "en")
        XCTAssertEqual(out, "I can't access your calendars. Allow Jarvis in System Settings, Privacy & Security.")
    }

    // MARK: next appointment

    private func ev(_ title: String, _ start: Date, allDay: Bool = false) -> AgendaEvent {
        AgendaEvent(title: title, start: start, isAllDay: allDay)
    }
    private func day(_ n: Int, _ hour: Int, _ minute: Int = 0) -> Date { at(hour, minute).addingTimeInterval(TimeInterval(n * 86400)) }

    func testNextEventPickedAmongSeveral() {
        let events = [ev("Later", day(2, 9)), ev("Soonest", day(0, 15)), ev("Middle", day(1, 8))]
        XCTAssertEqual(AgendaFormatter.nextEvent(in: events, after: at(10))?.title, "Soonest")
    }

    func testNextEventIgnoresPastAndAllDay() {
        let events = [ev("Past", at(8)), ev("Birthday", day(0, 11), allDay: true), ev("Upcoming", day(1, 9))]
        XCTAssertEqual(AgendaFormatter.nextEvent(in: events, after: at(10))?.title, "Upcoming")
        XCTAssertNil(AgendaFormatter.nextEvent(in: [ev("Past", at(8))], after: at(10)))
    }

    func testNextEventSevenDayWindow() {
        let now = at(10)
        XCTAssertEqual(AgendaFormatter.nextEvent(in: [ev("Edge", now.addingTimeInterval(7 * 86400))], after: now)?.title, "Edge")
        XCTAssertNil(AgendaFormatter.nextEvent(in: [ev("Too far", now.addingTimeInterval(7 * 86400 + 60))], after: now))
    }

    func testNextEventSentences() {
        let fr = AgendaFormatter(language: "fr", timeZone: utc)
        let now = at(10)
        XCTAssertEqual(fr.nextEventSentence(nil, now: now), "Tu n'as aucun rendez-vous dans les 7 prochains jours.")
        XCTAssertEqual(AgendaFormatter(language: "en", timeZone: utc).nextEventSentence(nil, now: now), "You have no appointments in the next 7 days.")
        XCTAssertEqual(fr.nextEventSentence(ev("Dentiste", day(0, 15)), now: now), "Ton prochain rendez-vous : Dentiste, aujourd'hui à 15:00.")
        XCTAssertEqual(fr.nextEventSentence(ev("Dentiste", day(1, 9, 30)), now: now), "Ton prochain rendez-vous : Dentiste, demain à 09:30.")
        let later = fr.nextEventSentence(ev("Dentiste", day(3, 9)), now: now)
        XCTAssertTrue(later.hasPrefix("Ton prochain rendez-vous : Dentiste, ") && later.hasSuffix(" à 09:00."), later)
    }

    func testNextEventActionEndToEnd() async {
        struct Fake: UpcomingEventsSource {
            let list: [AgendaEvent]
            func events(from start: Date, to end: Date) async throws -> [AgendaEvent] { list }
        }
        let now = at(10)
        let action = NextEventAction(source: Fake(list: [AgendaEvent(title: "Dentist", start: day(1, 9), isAllDay: false)]), now: { now })
        let out = await ActionRegistry([action]).execute(name: "next_event", arguments: [:], language: "en")
        XCTAssertTrue(out.hasPrefix("Your next appointment: Dentist, "), out) // day label depends on the local time zone
        let none = await ActionRegistry([NextEventAction(source: Fake(list: []), now: { now })]).execute(name: "next_event", arguments: [:], language: "en")
        XCTAssertEqual(none, "You have no appointments in the next 7 days.")
    }

    /// Reads the real agenda (prompts for permission the first time); run with JARVIS_LIVE_ACTIONS=1.
    func testLiveAgenda() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_ACTIONS"] != nil)
        let out = await ActionRegistry([TodayAgendaAction()]).execute(name: "today_agenda", arguments: [:], language: "fr")
        print("LIVE AGENDA: \(out)")
        XCTAssertFalse(out.isEmpty)
    }
}
