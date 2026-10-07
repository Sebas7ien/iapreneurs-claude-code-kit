import AppKit
import Foundation

public protocol AppLauncher: Sendable {
    func open(_ url: URL) async throws
}

public struct WorkspaceLauncher: AppLauncher {
    public init() {}

    public func open(_ url: URL) async throws {
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

public struct OpenAppAction: Action {
    public let name = "open_app"
    public let description = "Open (launch) an application installed on the Mac, by its name."
    public let parameters: JSONValue = .object([
        "type": .string("object"),
        "properties": .object(["name": .object(["type": .string("string"), "description": .string("Application name, e.g. Notes or Safari")])]),
        "required": .array([.string("name")]),
    ])

    private let resolver: AppResolver
    private let launcher: any AppLauncher

    public init(resolver: AppResolver = AppResolver(), launcher: any AppLauncher = WorkspaceLauncher()) {
        self.resolver = resolver
        self.launcher = launcher
    }

    public func run(arguments: [String: JSONValue], language: String) async throws -> String {
        let fr = language == "fr"
        guard let spoken = arguments["name"]?.stringValue, !spoken.isEmpty else {
            throw ActionError(fr ? "Quelle application veux-tu ouvrir ?" : "Which app should I open?")
        }
        guard let app = resolver.resolve(spoken) else {
            throw ActionError(fr ? "Je ne trouve pas l'application « \(spoken) »." : "I can't find an app called \"\(spoken)\".")
        }
        try await launcher.open(app.url)
        return fr ? "J'ouvre \(app.name)." : "Opening \(app.name)."
    }
}
