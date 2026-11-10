import XCTest
@testable import JarvisCore

final class MemoryStoreTests: XCTestCase {
    private var dir: URL!
    private var url: URL { dir.appendingPathComponent("Jarvis/memory.json") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("memstore-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private func store() -> FileMemoryStore { FileMemoryStore(url: url) }

    func testAddTrimsAndLists() throws {
        let s = store()
        let fact = try s.add("  My cat is called Misty \n")
        XCTAssertEqual(fact.text, "My cat is called Misty")
        XCTAssertEqual(s.facts(), [fact])
    }

    func testEmptyIsRejected() {
        XCTAssertThrowsError(try store().add("  \n ")) { XCTAssertEqual($0 as? MemoryError, .empty) }
    }

    func testDuplicateIgnoredCaseInsensitiveAndTrimmed() throws {
        let s = store()
        let first = try s.add("I live in Lyon")
        let second = try s.add("  i LIVE in lyon ")
        XCTAssertEqual(second, first)
        XCTAssertEqual(s.facts().count, 1)
    }

    func testPersistsAcrossReinstantiation() throws {
        let fact = try store().add("Coffee, no sugar")
        XCTAssertEqual(store().facts(), [fact])
    }

    func testMaxLengthIs200AfterTrim() throws {
        let s = store()
        XCTAssertNoThrow(try s.add("  " + String(repeating: "a", count: 200) + "  "))
        XCTAssertThrowsError(try s.add(String(repeating: "b", count: 201))) {
            XCTAssertEqual($0 as? MemoryError, .tooLong)
        }
        XCTAssertEqual(s.facts().count, 1)
    }

    func testMaxFactsIs50AndDuplicateStillIgnoredWhenFull() throws {
        let s = store()
        for i in 0..<50 { try s.add("fact \(i)") }
        XCTAssertThrowsError(try s.add("one too many")) { XCTAssertEqual($0 as? MemoryError, .full) }
        XCTAssertNoThrow(try s.add("FACT 3"))
        XCTAssertEqual(s.facts().count, 50)
    }

    func testCorruptedFileReadsEmptyAndRecovers() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: url)
        let s = store()
        XCTAssertEqual(s.facts(), [])
        XCTAssertNoThrow(try s.add("fresh start"))
        XCTAssertEqual(s.facts().map(\.text), ["fresh start"])
    }

    func testMissingFileIsEmpty() {
        XCTAssertEqual(store().facts(), [])
    }

    func testRemoveByID() throws {
        let s = store()
        let a = try s.add("alpha")
        let b = try s.add("beta")
        XCTAssertTrue(try s.remove(id: a.id))
        XCTAssertFalse(try s.remove(id: a.id))
        XCTAssertEqual(s.facts(), [b])
    }

    func testMatchingDoesNotRemoveAndForgetDoes() throws {
        let s = store()
        try s.add("My sister is called Anna")
        try s.add("Anna's birthday is in May")
        let keep = try s.add("I like tea")
        XCTAssertEqual(s.matching("ANNA").count, 2)
        XCTAssertEqual(s.facts().count, 3)
        let removed = try s.forget(matching: "anna")
        XCTAssertEqual(removed.count, 2)
        XCTAssertEqual(s.facts(), [keep])
        XCTAssertEqual(store().facts(), [keep])
    }

    func testEmptyQueryMatchesAndForgetsNothing() throws {
        let s = store()
        try s.add("something")
        XCTAssertEqual(s.matching("  "), [])
        XCTAssertEqual(try s.forget(matching: ""), [])
        XCTAssertEqual(s.facts().count, 1)
    }

    func testFileMode0600() throws {
        let s = store()
        try s.add("first")
        try s.add("second")
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        XCTAssertEqual(leftovers, ["memory.json"])
    }

    func testConcurrentAddsAreSafe() throws {
        let s = store()
        DispatchQueue.concurrentPerform(iterations: 40) { i in _ = try? s.add("fact \(i)") }
        XCTAssertEqual(s.facts().count, 40)
        XCTAssertEqual(store().facts().count, 40)
    }
}
