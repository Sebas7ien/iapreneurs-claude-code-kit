import Foundation

/// Supplies the OAuth bearer token for an MCP endpoint. `nil` means "send no Authorization header".
public protocol MCPTokenProvider: Sendable {
    func accessToken() async throws -> String?
}

public struct MCPTool: Sendable, Equatable {
    public let name: String
    public let description: String
    public let inputSchema: JSONValue

    public init(name: String, description: String, inputSchema: JSONValue) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

public struct MCPToolResult: Sendable, Equatable {
    /// Concatenation of the `text` content blocks.
    public let text: String
    public let isError: Bool

    public init(text: String, isError: Bool) {
        self.text = text
        self.isError = isError
    }
}

public struct MCPClientError: Error, LocalizedError, Equatable {
    public enum Kind: Equatable, Sendable {
        case insecureURL
        case oversized
        case timeout
        case httpStatus(Int)
        case rpc(code: Int)
        case decoding
        case transport
    }

    public let kind: Kind
    public let message: String

    public var errorDescription: String? { message }

    static let insecureURL = MCPClientError(kind: .insecureURL, message: "MCP : l'URL doit être en https (http autorisé seulement en loopback explicite).")
    static let oversized = MCPClientError(kind: .oversized, message: "MCP : réponse trop volumineuse.")
    static let timeout = MCPClientError(kind: .timeout, message: "MCP : le serveur n'a pas répondu à temps.")
    static let decoding = MCPClientError(kind: .decoding, message: "MCP : réponse illisible.")
    static let transport = MCPClientError(kind: .transport, message: "MCP : serveur injoignable.")
    static func httpStatus(_ code: Int) -> MCPClientError {
        MCPClientError(kind: .httpStatus(code), message: "MCP : le serveur a répondu avec le statut HTTP \(code).")
    }
    static func rpc(code: Int, message: String) -> MCPClientError {
        MCPClientError(kind: .rpc(code: code), message: "MCP : erreur du serveur (\(code)) : \(message)")
    }
}

/// Client for MCP servers over the "streamable HTTP" transport (spec 2025-03-26 / 2025-06-18).
public actor MCPClient {
    static let protocolVersion = "2025-06-18"

    private let endpoint: URL
    private let tokenProvider: MCPTokenProvider?
    private let session: URLSession
    private let maxResponseBytes: Int
    private let timeout: TimeInterval
    private let allowInsecureLoopback: Bool

    private var nextID = 1
    private var initialized = false
    private var sessionID: String?
    private var negotiatedVersion: String?

    public init(
        endpoint: URL,
        tokenProvider: MCPTokenProvider?,
        session: URLSession = .shared,
        maxResponseBytes: Int = 1_048_576,
        timeout: TimeInterval = 30,
        allowInsecureLoopback: Bool = false
    ) {
        self.endpoint = endpoint
        self.tokenProvider = tokenProvider
        self.session = session
        self.maxResponseBytes = maxResponseBytes
        self.timeout = timeout
        self.allowInsecureLoopback = allowInsecureLoopback
    }

    // MARK: - Public API

    public func initialize() async throws {
        try validateEndpoint()
        let result = try await rpc(method: "initialize", params: .object([
            "protocolVersion": .string(Self.protocolVersion),
            "capabilities": .object([:]),
            "clientInfo": .object(["name": .string("jarvis"), "version": .string("1.0")]),
        ]))
        if case .object(let o) = result, case .string(let v)? = o["protocolVersion"] { negotiatedVersion = v }
        else { negotiatedVersion = Self.protocolVersion }
        try await notify(method: "notifications/initialized")
        initialized = true
    }

    public func listTools() async throws -> [MCPTool] {
        try await ensureInitialized()
        var tools: [MCPTool] = []
        var cursor: String?
        var pages = 0
        repeat {
            var params: [String: JSONValue] = [:]
            if let cursor { params["cursor"] = .string(cursor) }
            let result = try await rpc(method: "tools/list", params: .object(params))
            guard case .object(let o) = result, case .array(let items)? = o["tools"] else { throw MCPClientError.decoding }
            for case .object(let t) in items {
                guard case .string(let name)? = t["name"] else { continue }
                tools.append(MCPTool(
                    name: name,
                    description: t["description"]?.stringValue ?? "",
                    inputSchema: t["inputSchema"] ?? .object(["type": .string("object")])
                ))
            }
            cursor = o["nextCursor"]?.stringValue
            pages += 1
        } while cursor != nil && pages < 50
        return tools
    }

    public func callTool(name: String, arguments: [String: JSONValue]) async throws -> MCPToolResult {
        try await ensureInitialized()
        let result = try await rpc(method: "tools/call", params: .object([
            "name": .string(name),
            "arguments": .object(arguments),
        ]))
        guard case .object(let o) = result else { throw MCPClientError.decoding }
        var parts: [String] = []
        if case .array(let blocks)? = o["content"] {
            for case .object(let b) in blocks where b["type"]?.stringValue == "text" {
                if let t = b["text"]?.stringValue { parts.append(t) }
            }
        }
        var isError = false
        if case .bool(let e)? = o["isError"] { isError = e }
        return MCPToolResult(text: parts.joined(separator: "\n"), isError: isError)
    }

    // MARK: - Transport

    private func ensureInitialized() async throws {
        if !initialized { try await initialize() }
    }

    private func validateEndpoint() throws {
        let scheme = endpoint.scheme?.lowercased()
        if scheme == "https" { return }
        let host = endpoint.host?.lowercased() ?? ""
        let loopback = ["127.0.0.1", "localhost", "::1"].contains(host)
        guard scheme == "http", loopback, allowInsecureLoopback else { throw MCPClientError.insecureURL }
    }

    private func rpc(method: String, params: JSONValue) async throws -> JSONValue {
        let id = nextID
        nextID += 1
        let message = JSONValue.object([
            "jsonrpc": .string("2.0"), "id": .number(Double(id)),
            "method": .string(method), "params": params,
        ])
        let (http, data) = try await post(message, expectID: id)
        if method == "initialize", let sid = http.value(forHTTPHeaderField: "Mcp-Session-Id"), !sid.isEmpty {
            sessionID = sid
        }
        guard let decoded = try? JSONDecoder().decode(JSONValue.self, from: data), case .object(let o) = decoded
        else { throw MCPClientError.decoding }
        if case .object(let err)? = o["error"] {
            var code = 0
            if case .number(let c)? = err["code"] { code = Int(c) }
            throw MCPClientError.rpc(code: code, message: err["message"]?.stringValue ?? "")
        }
        guard let result = o["result"] else { throw MCPClientError.decoding }
        return result
    }

    private func notify(method: String) async throws {
        let message = JSONValue.object(["jsonrpc": .string("2.0"), "method": .string(method)])
        _ = try await post(message, expectID: nil)
    }

    private func post(_ message: JSONValue, expectID: Int?) async throws -> (HTTPURLResponse, Data) {
        try validateEndpoint()
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let sessionID { request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id") }
        if let negotiatedVersion { request.setValue(negotiatedVersion, forHTTPHeaderField: "MCP-Protocol-Version") }
        if let token = try await tokenProvider?.accessToken(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(message)

        let session = self.session
        let limit = maxResponseBytes
        let origin = Origin(endpoint)
        let frozen = request
        return try await Self.withDeadline(timeout) {
            try await Self.perform(frozen, session: session, origin: origin, limit: limit, expectID: expectID)
        }
    }

    private static func withDeadline<T: Sendable>(
        _ seconds: TimeInterval, _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(max(seconds, 0) * 1_000_000_000))
                throw MCPClientError.timeout
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw MCPClientError.transport }
            return first
        }
    }

    private static func perform(
        _ request: URLRequest, session: URLSession, origin: Origin, limit: Int, expectID: Int?
    ) async throws -> (HTTPURLResponse, Data) {
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request, delegate: RedirectGuard(origin: origin))
        } catch let error as URLError {
            if error.code == .cancelled { throw error }
            throw error.code == .timedOut ? MCPClientError.timeout : MCPClientError.transport
        }
        guard let http = response as? HTTPURLResponse else { throw MCPClientError.decoding }
        guard (200..<300).contains(http.statusCode) else { throw MCPClientError.httpStatus(http.statusCode) }
        guard let expectID else { return (http, Data()) }
        if http.expectedContentLength > Int64(limit) { throw MCPClientError.oversized }

        let isSSE = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased().contains("text/event-stream")
        var count = 0
        var body = Data()
        var line: [UInt8] = []
        var eventData: [String] = []

        /// Returns the event payload if it is the JSON-RPC response to `expectID`.
        func dispatch() -> Data? {
            defer { eventData.removeAll() }
            guard !eventData.isEmpty else { return nil }
            let payload = Data(eventData.joined(separator: "\n").utf8)
            guard let v = try? JSONDecoder().decode(JSONValue.self, from: payload), case .object(let o) = v,
                  case .number(let n)? = o["id"], n == Double(expectID),
                  o["result"] != nil || o["error"] != nil
            else { return nil }
            return payload
        }

        do {
            for try await byte in bytes {
                count += 1
                if count > limit { throw MCPClientError.oversized }
                if !isSSE { body.append(byte); continue }
                if byte != 0x0A { line.append(byte); continue }
                if line.last == 0x0D { line.removeLast() }
                let text = String(decoding: line, as: UTF8.self)
                line.removeAll(keepingCapacity: true)
                if text.isEmpty {
                    if let payload = dispatch() { return (http, payload) }
                } else if text.hasPrefix("data:") {
                    var value = text.dropFirst(5)
                    if value.first == " " { value = value.dropFirst() }
                    eventData.append(String(value))
                }
            }
        } catch let error as URLError {
            if error.code == .cancelled { throw error }
            throw error.code == .timedOut ? MCPClientError.timeout : MCPClientError.transport
        }
        if isSSE {
            if let payload = dispatch() { return (http, payload) }
            throw MCPClientError.decoding
        }
        guard !body.isEmpty else { throw MCPClientError.decoding }
        return (http, body)
    }
}

/// Scheme + host + port, used to decide whether a redirect stays on the original origin.
private struct Origin: Sendable, Equatable {
    let scheme: String
    let host: String
    let port: Int

    init(_ url: URL) {
        scheme = url.scheme?.lowercased() ?? ""
        host = url.host?.lowercased() ?? ""
        port = url.port ?? (scheme == "https" ? 443 : scheme == "http" ? 80 : 0)
    }
}

/// Follows same-origin redirects only; a cross-origin redirect is refused so the bearer token never leaves the origin
/// (the 3xx response is then surfaced as an HTTP status error).
private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    private let origin: Origin

    init(origin: Origin) { self.origin = origin }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        if let url = request.url, Origin(url) == origin { completionHandler(request) } else { completionHandler(nil) }
    }
}
