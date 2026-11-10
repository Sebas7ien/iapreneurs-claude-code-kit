import Foundation
import Testing
@testable import JarvisCore

@Suite struct CurrentTimeActionTests {
    /// Builds a UTC instant.
    private func utc(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    private func run(_ date: Date, _ language: String) async throws -> String {
        try await CurrentTimeAction(now: { date }).run(arguments: [:], language: language)
    }

    @Test func frFormats() async throws {
        // January: Paris = UTC+1
        #expect(try await run(utc(2026, 1, 15, 12, 58), "fr") == "13 heures 58")
        #expect(try await run(utc(2026, 1, 15, 13, 0), "fr") == "14 heures")
        #expect(try await run(utc(2026, 1, 15, 13, 5), "fr") == "14 heures 05")
        #expect(try await run(utc(2026, 1, 14, 23, 7), "fr") == "0 heure 07")
        #expect(try await run(utc(2026, 1, 15, 0, 0), "fr") == "1 heure")
    }

    @Test func enFormat() async throws {
        #expect(try await run(utc(2026, 1, 15, 12, 58), "en") == "13:58")
        #expect(try await run(utc(2026, 1, 14, 23, 7), "en") == "00:07")
    }

    @Test func usesParisTimezoneWithDST() async throws {
        // Same UTC clock time, winter (+1) vs summer (+2)
        #expect(try await run(utc(2026, 1, 15, 12, 0), "en") == "13:00")
        #expect(try await run(utc(2026, 7, 15, 12, 0), "en") == "14:00")
    }

    @Test func schemaAndName() {
        let action = CurrentTimeAction()
        #expect(action.name == "current_time")
        #expect(action.parameters == .object(["type": .string("object"), "properties": .object([:])]))
    }
}
