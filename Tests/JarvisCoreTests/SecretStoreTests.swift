import XCTest
@testable import JarvisCore

final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    init(_ initial: [String: String] = [:]) { values = initial }

    func get(_ account: String) -> String? { lock.withLock { values[account] } }
    func set(_ value: String, for account: String) throws { lock.withLock { values[account] = value } }
    func delete(_ account: String) throws { _ = lock.withLock { values.removeValue(forKey: account) } }
}

final class SecretStoreTests: XCTestCase {
    private func exerciseRoundTrip(_ store: any SecretStore) throws {
        XCTAssertNil(store.get("k"))
        try store.set("one", for: "k")
        XCTAssertEqual(store.get("k"), "one")
        try store.set("two", for: "k")
        XCTAssertEqual(store.get("k"), "two")
        try store.delete("k")
        XCTAssertNil(store.get("k"))
        XCTAssertNoThrow(try store.delete("k"))
    }

    func testKeychainExistsMatchesStoredState() throws {
        let store = KeychainSecretStore(service: "com.jarvis-anglais.tests.\(UUID().uuidString)")
        defer { try? store.delete("k") }
        XCTAssertFalse(store.exists("k"))
        try store.set("secret", for: "k")
        XCTAssertTrue(store.exists("k"))
        try store.delete("k")
        XCTAssertFalse(store.exists("k"))
    }

    func testInMemoryStore() throws {
        try exerciseRoundTrip(InMemorySecretStore())
    }

    func testKeychainEntryVisibleToSecurityCLI() throws {
        let service = "com.jarvis-anglais.tests.\(UUID().uuidString)"
        let store = KeychainSecretStore(service: service)
        defer { try? store.delete("k") }
        func cliFinds() throws -> Bool {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
            process.arguments = ["find-generic-password", "-s", service, "-a", "k"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        }
        XCTAssertFalse(try cliFinds())
        try store.set("secret", for: "k")
        XCTAssertTrue(try cliFinds())
    }

    func testKeychainRoundTrip() throws {
        let store = KeychainSecretStore(service: "com.jarvis-anglais.tests.\(UUID().uuidString)")
        defer { try? store.delete("k") }
        try exerciseRoundTrip(store)
    }
}
