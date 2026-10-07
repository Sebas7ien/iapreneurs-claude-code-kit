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

    /// Reads the real agenda (prompts for permission the first time); run with JARVIS_LIVE_ACTIONS=1.
    func testLiveAgenda() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_ACTIONS"] != nil)
        let out = await ActionRegistry([TodayAgendaAction()]).execute(name: "today_agenda", arguments: [:], language: "fr")
        print("LIVE AGENDA: \(out)")
        XCTAssertFalse(out.isEmpty)
    }
}
