import Foundation
import Network

/// One-shot HTTP listener for the OAuth redirect. Bound to 127.0.0.1 only, ephemeral port.
/// Serves exactly one `GET /callback`, then closes (also on timeout and on task cancellation).
public final class MCPLoopbackServer: @unchecked Sendable {
    public static let callbackPath = "/callback"

    private let queue = DispatchQueue(label: "jarvis.mcp.loopback")
    private let lock = NSLock()
    private var listener: NWListener?
    private var port: Int?
    private var connections: [NWConnection] = []
    private var claimed = false
    private var result: Result<URL, Error>?
    private var waiter: CheckedContinuation<URL, Error>?

    public init() {}

    /// Binds the listener and returns the chosen port. The redirect URI is
    /// `http://127.0.0.1:<port>/callback`.
    public func start() async throws -> Int {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)

        final class Once: @unchecked Sendable { var done = false }
        let once = Once()
        return try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    guard !once.done, let value = listener.port?.rawValue else { return }
                    once.done = true
                    self?.setPort(Int(value))
                    continuation.resume(returning: Int(value))
                case .failed(let error):
                    if !once.done {
                        once.done = true
                        continuation.resume(throwing: error)
                    }
                    self?.finish(.failure(error))
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            lock.lock()
            self.listener = listener
            lock.unlock()
            listener.start(queue: queue)
        }
    }

    /// Waits for the single callback and returns its full URL (path + query).
    public func waitForCallback(timeout: TimeInterval) async throws -> URL {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                lock.lock()
                if let result {
                    lock.unlock()
                    continuation.resume(with: result)
                    return
                }
                waiter = continuation
                lock.unlock()
                queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                    self?.finish(.failure(MCPOAuthError("Délai d'autorisation dépassé.")))
                }
            }
        } onCancel: {
            self.finish(.failure(CancellationError()))
        }
    }

    /// Closes the listener and every open connection. Safe to call several times.
    public func stop() {
        finish(.failure(CancellationError()))
    }

    // MARK: Internals

    private func setPort(_ value: Int) {
        lock.lock()
        port = value
        lock.unlock()
    }

    private func finish(_ outcome: Result<URL, Error>) {
        lock.lock()
        guard result == nil else {
            lock.unlock()
            return
        }
        result = outcome
        let pending = waiter
        waiter = nil
        let activeListener = listener
        listener = nil
        let open = connections
        connections = []
        lock.unlock()

        activeListener?.stateUpdateHandler = nil
        activeListener?.newConnectionHandler = nil
        activeListener?.cancel()
        open.forEach { $0.cancel() }
        pending?.resume(with: outcome)
    }

    private func accept(_ connection: NWConnection) {
        lock.lock()
        if result != nil {
            lock.unlock()
            connection.cancel()
            return
        }
        connections.append(connection)
        lock.unlock()
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let end = buffer.range(of: Data("\r\n".utf8)) {
                let line = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
                self.respond(to: connection, requestLine: line)
                return
            }
            if error != nil || isComplete || buffer.count > 8192 {
                connection.cancel()
                return
            }
            self.receive(connection, buffer: buffer)
        }
    }

    private func respond(to connection: NWConnection, requestLine: String) {
        let parts = requestLine.split(separator: " ")
        let target = parts.count >= 2 ? String(parts[1]) : ""
        let path = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        guard parts.first == "GET", path == Self.callbackPath else {
            send(connection, status: "404 Not Found", body: "Not found") { }
            return
        }

        lock.lock()
        let allowed = !claimed && result == nil
        if allowed { claimed = true }
        let boundPort = port
        lock.unlock()
        guard allowed, let boundPort else {
            connection.cancel()
            return
        }

        let url = URL(string: "http://127.0.0.1:\(boundPort)\(target)")
        send(connection, status: "200 OK", body: Self.page) { [weak self] in
            if let url {
                self?.finish(.success(url))
            } else {
                self?.finish(.failure(MCPOAuthError("Réponse d'autorisation illisible.")))
            }
        }
    }

    private func send(_ connection: NWConnection, status: String, body: String, then completion: @escaping @Sendable () -> Void) {
        let payload = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\n"
            + "Content-Length: \(payload.count)\r\nCache-Control: no-store\r\n"
            + "Referrer-Policy: no-referrer\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + payload, completion: .contentProcessed { _ in
            connection.cancel()
            completion()
        })
    }

    private static let page = """
        <!doctype html><html><head><meta charset="utf-8"><title>Jarvis</title></head>\
        <body style="font-family:-apple-system,sans-serif;text-align:center;margin-top:20vh">\
        <h2>Jarvis is connected.</h2><p>You can close this window.</p></body></html>
        """
}
