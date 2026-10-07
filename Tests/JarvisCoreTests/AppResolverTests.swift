import XCTest
@testable import JarvisCore

struct FakeCatalog: AppCatalog {
    let names: [String]
    func installedApps() -> [InstalledApp] {
        names.map { InstalledApp(name: $0, url: URL(fileURLWithPath: "/Applications/\($0).app")) }
    }
}

final class AppResolverTests: XCTestCase {
    private let catalog = FakeCatalog(names: ["Notes", "Notes Helper", "Visual Studio Code", "Safari", "Calendrier"])

    private func aliasesFile(_ json: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("aliases-\(UUID().uuidString).json")
        try! json.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testExactAndCaseInsensitive() {
        let r = AppResolver(catalog: catalog, aliasesURL: nil)
        XCTAssertEqual(r.resolve("Notes")?.name, "Notes")
        XCTAssertEqual(r.resolve("safari")?.name, "Safari")
        XCTAssertEqual(r.resolve("calendrier")?.name, "Calendrier")
    }

    func testFuzzyMatch() {
        let r = AppResolver(catalog: catalog, aliasesURL: nil)
        XCTAssertEqual(r.resolve("visual studio")?.name, "Visual Studio Code")
        XCTAssertEqual(r.resolve("Visual Studio Code")?.name, "Visual Studio Code")
        XCTAssertEqual(r.resolve("note")?.name, "Notes")
    }

    func testAlias() {
        let r = AppResolver(catalog: catalog, aliasesURL: aliasesFile(#"{"vscode": "Visual Studio Code", "Agenda": "Calendrier"}"#))
        XCTAssertEqual(r.resolve("VSCode")?.name, "Visual Studio Code")
        XCTAssertEqual(r.resolve("agenda")?.name, "Calendrier")
    }

    func testUnknownAndMissingAliasFile() {
        let r = AppResolver(catalog: catalog, aliasesURL: URL(fileURLWithPath: "/nonexistent/aliases.json"))
        XCTAssertNil(r.resolve("Photoshop"))
        XCTAssertNil(r.resolve("  "))
    }

    func testInvalidAliasFileIsIgnored() {
        let r = AppResolver(catalog: catalog, aliasesURL: aliasesFile("not json"))
        XCTAssertEqual(r.resolve("Safari")?.name, "Safari")
    }

    func testOpenAppActionUsesLauncher() async throws {
        final class Spy: AppLauncher, @unchecked Sendable {
            var opened: [URL] = []
            func open(_ url: URL) async throws { opened.append(url) }
        }
        let spy = Spy()
        let action = OpenAppAction(resolver: AppResolver(catalog: catalog, aliasesURL: nil), launcher: spy)
        let out = try await action.run(arguments: ["name": .string("visual studio")], language: "en")
        XCTAssertEqual(out, "Opening Visual Studio Code.")
        XCTAssertEqual(spy.opened.map(\.lastPathComponent), ["Visual Studio Code.app"])
        do {
            _ = try await action.run(arguments: ["name": .string("Photoshop")], language: "fr")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Je ne trouve pas l'application « Photoshop ».")
        }
    }

    /// Really launches Notes; run with JARVIS_LIVE_ACTIONS=1.
    func testLiveOpenNotes() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JARVIS_LIVE_ACTIONS"] != nil)
        let out = try await OpenAppAction().run(arguments: ["name": .string("Notes")], language: "fr")
        print("LIVE OPEN: \(out)")
        try await Task.sleep(for: .seconds(2))
        XCTAssertTrue(NSWorkspace.shared.runningApplications.contains { $0.localizedName == "Notes" })
    }
}
