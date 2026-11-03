import XCTest
@testable import JarvisCore

final class PhononClientTests: XCTestCase {
    private func makeClient() -> PhononClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return PhononClient(session: URLSession(configuration: config))
    }

    private func response(_ request: URLRequest, status: Int = 200) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    private func body(of request: URLRequest) -> Data {
        let stream = request.httpBodyStream!
        stream.open()
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }

    func testBuildsSpeechRequestAndReturnsAudio() async throws {
        nonisolated(unsafe) var sent: [String: Any] = [:]
        nonisolated(unsafe) var method: String?
        nonisolated(unsafe) var path: String?
        let audio = Data([0x52, 0x49, 0x46, 0x46])
        MockURLProtocol.handler = { request in
            method = request.httpMethod
            path = request.url?.path
            sent = try JSONSerialization.jsonObject(with: self.body(of: request)) as! [String: Any]
            return (self.response(request), audio)
        }
        let data = try await makeClient().speech(text: "Hello", voice: "Elodie-Rose")
        XCTAssertEqual(data, audio)
        XCTAssertEqual(method, "POST")
        XCTAssertEqual(path, "/v1/audio/speech")
        XCTAssertEqual(sent["model"] as? String, "phonon")
        XCTAssertEqual(sent["input"] as? String, "Hello")
        XCTAssertEqual(sent["voice"] as? String, "Elodie-Rose")
        XCTAssertEqual(sent["response_format"] as? String, "wav")
    }

    func testNon200ThrowsHttpStatus() async {
        MockURLProtocol.handler = { request in (self.response(request, status: 400), Data("bad voice".utf8)) }
        do {
            _ = try await makeClient().speech(text: "Hi", voice: "x")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? PhononError, .httpStatus(400))
        }
    }

    func testTimeoutThrowsTimeout() async {
        MockURLProtocol.handler = { _ in throw URLError(.timedOut) }
        do {
            _ = try await makeClient().speech(text: "Hi", voice: "x")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? PhononError, .timeout)
        }
    }

    func testConnectionRefusedThrowsUnreachable() async {
        MockURLProtocol.handler = { _ in throw URLError(.cannotConnectToHost) }
        do {
            _ = try await makeClient().speech(text: "Hi", voice: "x")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? PhononError, .unreachable)
        }
    }

    func testEmptyBodyThrowsEmptyAudio() async {
        MockURLProtocol.handler = { request in (self.response(request), Data()) }
        do {
            _ = try await makeClient().speech(text: "Hi", voice: "x")
            XCTFail("expected error")
        } catch {
            XCTAssertEqual(error as? PhononError, .emptyAudio)
        }
    }
}
