import XCTest
@testable import JarvisCore

final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _spoken: [String] = []
    private var _ran = 0
    var spoken: [String] { lock.withLock { _spoken } }
    var ran: Int { lock.withLock { _ran } }
    func say(_ s: String) { lock.withLock { _spoken.append(s) } }
    func didRun() { lock.withLock { _ran += 1 } }
}

struct SensitiveAction: Action {
    let name = "dangerous"
    let description = "Sensitive fake action"
    let parameters: JSONValue = .object(["type": .string("object")])
    let requiresConfirmation = true
    let recorder: Recorder
    func run(arguments: [String: JSONValue], language: String) async throws -> String {
        recorder.didRun()
        return "done"
    }
}

final class ConfirmationTests: XCTestCase {
    func testYesNoParser() {
        let p = YesNoParser()
        for s in ["oui", "Oui.", "ouais", "vas-y", "Vas-y !", "yes", "Yeah", "go ahead", "Oui, vas-y"] {
            XCTAssertEqual(p.parse(s), .yes, s)
        }
        for s in ["non", "Non.", "annule", "no", "cancel", "non annule"] {
            XCTAssertEqual(p.parse(s), .no, s)
        }
        for s in ["", "peut-être", "euh", "oui non", "what time is it", "Jarvis ouvre Notes"] {
            XCTAssertEqual(p.parse(s), .ambiguous, s)
        }
    }

    private func gate(_ rec: Recorder, answer: String?, delay: Duration = .zero, timeout: Duration = .seconds(1)) -> ConfirmationGate {
        ConfirmationGate(timeout: timeout, speak: { rec.say($0) }, listen: {
            try? await Task.sleep(for: delay)
            return answer
        })
    }

    func testOnlyYesConfirms() async {
        for (answer, expected) in [("oui", true), ("non", false), ("peut-être", false), ("", false)] as [(String, Bool)] {
            let rec = Recorder()
            let result = await gate(rec, answer: answer).confirm("Sûr ?")
            XCTAssertEqual(result, expected, answer)
            XCTAssertEqual(rec.spoken, ["Sûr ?"])
        }
    }

    func testNothingHeardCancels() async {
        let result = await gate(Recorder(), answer: nil).confirm("Sûr ?")
        XCTAssertFalse(result)
    }

    func testTimeoutCancelsEvenIfYesComesLate() async {
        let result = await gate(Recorder(), answer: "oui", delay: .seconds(2), timeout: .milliseconds(100)).confirm("Sûr ?")
        XCTAssertFalse(result)
    }

    func testSensitiveActionRunsOnlyAfterYes() async {
        let rec = Recorder()
        let registry = ActionRegistry([SensitiveAction(recorder: rec)])

        let refused = await registry.execute(name: "dangerous", arguments: [:], language: "en", confirm: { _ in false })
        XCTAssertEqual(refused, "Okay, cancelled.")
        XCTAssertEqual(rec.ran, 0)

        let noGate = await registry.execute(name: "dangerous", arguments: [:], language: "en")
        XCTAssertEqual(noGate, "Okay, cancelled.")
        XCTAssertEqual(rec.ran, 0)

        let yesGate = gate(rec, answer: "yes")
        let ok = await registry.execute(name: "dangerous", arguments: [:], language: "en", confirm: { await yesGate.confirm($0) })
        XCTAssertEqual(ok, "done")
        XCTAssertEqual(rec.ran, 1)
        XCTAssertEqual(rec.spoken, ["Do you confirm?"])

        let maybeGate = gate(rec, answer: "maybe")
        let maybe = await registry.execute(name: "dangerous", arguments: [:], language: "en", confirm: { await maybeGate.confirm($0) })
        XCTAssertEqual(maybe, "Okay, cancelled.")
        XCTAssertEqual(rec.ran, 1)
    }

    func testNonSensitiveActionSkipsConfirmation() async {
        let registry = ActionRegistry([EchoAction()])
        let out = await registry.execute(name: "echo", arguments: ["text": .string("x")], language: "en", confirm: { _ in
            XCTFail("must not ask"); return false
        })
        XCTAssertEqual(out, "x")
    }
}
