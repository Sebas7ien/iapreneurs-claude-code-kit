import Foundation

public enum PhononError: Error, Equatable, LocalizedError {
    case unreachable
    case timeout
    case httpStatus(Int)
    case emptyAudio

    public var errorDescription: String? {
        switch self {
        case .unreachable: "Ollama ne répond pas sur localhost:11434."
        case .timeout: "Phonon n'a pas répondu à temps."
        case .httpStatus(let code): "Phonon a répondu avec le statut HTTP \(code)."
        case .emptyAudio: "Phonon a renvoyé un audio vide."
        }
    }
}

/// Client for Ollama's `POST /v1/audio/speech` (Phonon TTS, WAV 24 kHz mono).
public struct PhononClient: Sendable {
    public let baseURL: URL
    public let model: String
    public let timeout: TimeInterval
    private let session: URLSession

    public init(
        baseURL: URL = URL(string: "http://localhost:11434")!,
        model: String = PhononSettings.defaultModel,
        timeout: TimeInterval = 10,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.model = model
        self.timeout = timeout
        self.session = session
    }

    /// Synthesizes `text` with `voice` and returns the WAV bytes.
    public func speech(text: String, voice: String) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/audio/speech"))
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(
            RequestBody(model: model, input: text, voice: voice)
        )
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw PhononError.timeout
        } catch let error as URLError where Self.isConnectionFailure(error) {
            throw PhononError.unreachable
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw PhononError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        guard !data.isEmpty else { throw PhononError.emptyAudio }
        return data
    }

    private static func isConnectionFailure(_ error: URLError) -> Bool {
        [.cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet]
            .contains(error.code)
    }

    private struct RequestBody: Encodable {
        let model: String
        let input: String
        let voice: String
        let response_format = "wav"
    }
}
