import Foundation

/// A short fact the user asked Jarvis to remember. Stored locally only.
public struct MemoryFact: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let text: String
    public let createdAt: Date

    public init(id: UUID = UUID(), text: String, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        // Whole seconds: the file stores ISO 8601 dates, so a round trip must be lossless.
        self.createdAt = Date(timeIntervalSince1970: createdAt.timeIntervalSince1970.rounded(.down))
    }
}

public enum MemoryError: Error, Equatable, Sendable {
    /// The fact is empty after trimming.
    case empty
    /// The trimmed fact exceeds `FileMemoryStore.maxFactLength` characters.
    case tooLong
    /// `FileMemoryStore.maxFacts` facts are already stored.
    case full
    /// The file could not be written.
    case writeFailed
}

public protocol MemoryStore: Sendable {
    func facts() -> [MemoryFact]
    /// Stores a trimmed fact. A duplicate (case-insensitive, trimmed) is ignored and the existing fact is returned.
    @discardableResult
    func add(_ text: String) throws -> MemoryFact
    /// Removes the fact with this id. Returns false if there is none.
    @discardableResult
    func remove(id: UUID) throws -> Bool
    /// Facts containing `query` (case-insensitive substring), without removing them. Empty query matches nothing.
    func matching(_ query: String) -> [MemoryFact]
    /// Removes every fact matching `query` and returns them. Empty query removes nothing.
    @discardableResult
    func forget(matching query: String) throws -> [MemoryFact]
}

/// JSON-file-backed store in Application Support/Jarvis. The file is 0600 and never leaves that directory.
/// Fact contents are never logged. A missing or corrupted file reads as an empty list.
public final class FileMemoryStore: MemoryStore, @unchecked Sendable {
    public static let maxFacts = 50
    public static let maxFactLength = 200

    public static let defaultURL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Jarvis/memory.json")

    private let url: URL
    private let lock = NSLock()

    public init(url: URL = FileMemoryStore.defaultURL) {
        self.url = url
    }

    public func facts() -> [MemoryFact] {
        lock.lock(); defer { lock.unlock() }
        return load()
    }

    @discardableResult
    public func add(_ text: String) throws -> MemoryFact {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw MemoryError.empty }
        guard trimmed.count <= Self.maxFactLength else { throw MemoryError.tooLong }
        lock.lock(); defer { lock.unlock() }
        var all = load()
        if let existing = all.first(where: { $0.text.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return existing
        }
        guard all.count < Self.maxFacts else { throw MemoryError.full }
        let fact = MemoryFact(text: trimmed)
        all.append(fact)
        try save(all)
        return fact
    }

    @discardableResult
    public func remove(id: UUID) throws -> Bool {
        lock.lock(); defer { lock.unlock() }
        var all = load()
        guard let index = all.firstIndex(where: { $0.id == id }) else { return false }
        all.remove(at: index)
        try save(all)
        return true
    }

    public func matching(_ query: String) -> [MemoryFact] {
        lock.lock(); defer { lock.unlock() }
        return Self.filter(load(), query)
    }

    @discardableResult
    public func forget(matching query: String) throws -> [MemoryFact] {
        lock.lock(); defer { lock.unlock() }
        let all = load()
        let removed = Self.filter(all, query)
        guard !removed.isEmpty else { return [] }
        let ids = Set(removed.map(\.id))
        try save(all.filter { !ids.contains($0.id) })
        return removed
    }

    // MARK: Private

    private static func filter(_ facts: [MemoryFact], _ query: String) -> [MemoryFact] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return facts.filter { $0.text.range(of: needle, options: .caseInsensitive) != nil }
    }

    /// Caller holds the lock.
    private func load() -> [MemoryFact] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([MemoryFact].self, from: data)) ?? []
    }

    /// Caller holds the lock. Writes a 0600 temp file next to the target, then renames it over.
    private func save(_ facts: [MemoryFact]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        let tmp = dir.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        do {
            let data = try encoder.encode(facts)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard fm.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw MemoryError.writeFailed
            }
            if fm.fileExists(atPath: url.path) {
                _ = try fm.replaceItemAt(url, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: url)
            }
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            try? fm.removeItem(at: tmp)
            throw MemoryError.writeFailed
        }
    }
}
