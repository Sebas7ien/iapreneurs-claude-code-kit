import Foundation

public struct InstalledApp: Sendable, Equatable {
    public let name: String
    public let url: URL
    public init(name: String, url: URL) {
        self.name = name
        self.url = url
    }
}

public protocol AppCatalog: Sendable {
    func installedApps() -> [InstalledApp]
}

/// Scans the standard application folders for `.app` bundles.
public struct SystemAppCatalog: AppCatalog {
    public init() {}

    public func installedApps() -> [InstalledApp] {
        let roots = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                     NSHomeDirectory() + "/Applications"]
        var apps: [InstalledApp] = []
        for root in roots {
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
            for entry in entries where entry.hasSuffix(".app") {
                apps.append(InstalledApp(name: String(entry.dropLast(4)), url: URL(fileURLWithPath: root).appendingPathComponent(entry)))
            }
        }
        return apps
    }
}

/// Maps a spoken app name to an installed app: alias, then exact, then fuzzy.
public struct AppResolver: Sendable {
    public static let defaultAliasesURL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Jarvis/aliases.json")

    private let catalog: any AppCatalog
    private let aliases: [String: String]

    /// `aliasesURL` points to a JSON object `{"spoken name": "App Name"}`; a missing or invalid file means no aliases.
    public init(catalog: any AppCatalog = SystemAppCatalog(), aliasesURL: URL? = AppResolver.defaultAliasesURL) {
        self.catalog = catalog
        var loaded: [String: String] = [:]
        if let url = aliasesURL, let data = try? Data(contentsOf: url),
           let dict = try? JSONDecoder().decode([String: String].self, from: data) {
            loaded = Dictionary(dict.map { (Self.normalize($0.key), $0.value) }, uniquingKeysWith: { _, last in last })
        }
        self.aliases = loaded
    }

    public func resolve(_ spoken: String) -> InstalledApp? {
        let apps = catalog.installedApps()
        let query = Self.normalize(spoken)
        guard !query.isEmpty else { return nil }
        let target = aliases[query].map(Self.normalize) ?? query

        if let exact = apps.first(where: { Self.normalize($0.name) == target }) { return exact }

        let tokens = target.split(separator: " ").map(String.init)
        let matches = apps.filter { app in
            let name = Self.normalize(app.name)
            return tokens.allSatisfy { name.contains($0) }
        }
        // Shortest name = closest to the query ("Notes" over "Notes Helper").
        return matches.min { $0.name.count < $1.name.count }
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
