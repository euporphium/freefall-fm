import Foundation
import Synchronization

public struct SpeechModel: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
}

/// ElevenLabs text-to-speech. Audio is requested as raw 24 kHz PCM so it can be played
/// as it arrives.
///
/// Two transports, because the models differ: the real-time dialogue models (including
/// the default, v4 Turbo) are served over the Text to Dialogue WebSocket, everything
/// else over the streaming HTTP endpoint.
public final class ElevenLabsProvider: SpeechProvider {
    public static let defaultModel = "eleven_v4_turbo"

    /// Offered before the account's own model list has loaded.
    public static let builtInModels = [
        SpeechModel(id: "eleven_v4_turbo", name: "Eleven v4 Turbo"),
        SpeechModel(id: "eleven_flash_v2_5", name: "Eleven Flash v2.5"),
        SpeechModel(id: "eleven_multilingual_v2", name: "Eleven Multilingual v2"),
        SpeechModel(id: "eleven_v4", name: "Eleven v4"),
    ]

    public let sampleRate: Double = 24_000
    private static let outputFormat = "pcm_24000"
    /// Longest silence from the server before a request is abandoned.
    private static let idleTimeout: TimeInterval = 30

    private let apiKey: @Sendable () async throws -> String?
    private let baseURL: String
    private let session: URLSession
    private let reportedLimits = Mutex<[String: Int]>([:])

    /// `baseURL` is only for tests, which point it at a local server.
    public init(
        apiKey: @escaping @Sendable () async throws -> String?,
        baseURL: String = "https://api.elevenlabs.io",
        session: URLSession = .shared
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.session = session
    }

    static func usesDialogueSocket(_ model: String) -> Bool {
        model == "eleven_v4_turbo" || model == "eleven_v3_conversational"
    }

    public func characterLimit(model: String) -> Int {
        if let reported = reportedLimits.withLock({ $0[model] }) { return reported }
        // ElevenLabs' documented limits, checked December 2026.
        return switch model {
        case "eleven_v4_turbo", "eleven_v4": 100_000
        case "eleven_flash_v2_5": 40_000
        case "eleven_flash_v2": 30_000
        case "eleven_multilingual_v2": 10_000
        default: 5_000
        }
    }

    // MARK: Voices and models

    public func voices() async throws -> [Voice] {
        struct Page: Decodable {
            struct Item: Decodable {
                let voice_id: String
                let name: String?
                let preview_url: String?
            }
            let voices: [Item]
            let has_more: Bool
            let next_page_token: String?
        }

        var voices: [Voice] = []
        var token: String?
        repeat {
            var query = [
                URLQueryItem(name: "page_size", value: "100"),
                URLQueryItem(name: "include_total_count", value: "false"),
            ]
            if let token { query.append(URLQueryItem(name: "next_page_token", value: token)) }
            let page: Page = try await get("/v2/voices", query: query)
            voices += page.voices.map {
                Voice(id: $0.voice_id, name: $0.name ?? $0.voice_id, previewURL: $0.preview_url.flatMap(URL.init))
            }
            token = page.has_more ? page.next_page_token : nil
        } while token != nil

        var seen = Set<String>()
        return voices.filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func models() async throws -> [SpeechModel] {
        struct Item: Decodable {
            let model_id: String
            let name: String?
            let can_do_text_to_speech: Bool?
            let requires_alpha_access: Bool?
            let maximum_text_length_per_request: Int?
        }

        let items: [Item] = try await get("/v1/models")
        reportedLimits.withLock { limits in
            for item in items {
                if let limit = item.maximum_text_length_per_request, limit > 0 { limits[item.model_id] = limit }
            }
        }
        return items
            .filter { $0.can_do_text_to_speech == true && $0.requires_alpha_access != true }
            .map { SpeechModel(id: $0.model_id, name: $0.name ?? $0.model_id) }
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(string: baseURL + path)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!, timeoutInterval: Self.idleTimeout)
        request.setValue(try await requireKey(), forHTTPHeaderField: "xi-api-key")
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            guard status == 200 else { throw ElevenLabsErrors.error(status: status, body: data) }
            return try JSONDecoder().decode(T.self, from: data)
        } catch is DecodingError {
            throw SpeechError.rejected("sent a response this app does not understand.")
        } catch {
            throw SpeechError.describing(error)
        }
    }

    private func requireKey() async throws -> String {
        guard let key = try await apiKey(), !key.isEmpty else { throw SpeechError.missingAPIKey }
        return key
    }

    // MARK: Synthesis

    public func synthesize(text: String, voiceID: String, model: String) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let key = try await self.requireKey()
                    guard !voiceID.isEmpty else { throw SpeechError.noVoiceSelected }
                    if Self.usesDialogueSocket(model) {
                        try await self.streamDialogue(text, voiceID, model, key) { continuation.yield($0) }
                    } else {
                        try await self.streamHTTP(text, voiceID, model, key) { continuation.yield($0) }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: SpeechError.describing(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func httpRequest(_ text: String, _ voiceID: String, _ model: String, _ key: String) throws -> URLRequest {
        guard let voice = voiceID.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string:
                "\(baseURL)/v1/text-to-speech/\(voice)/stream?output_format=\(Self.outputFormat)")
        else { throw SpeechError.voiceUnavailable("Its ID is not valid.") }
        var request = URLRequest(url: url, timeoutInterval: Self.idleTimeout)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["text": text, "model_id": model])
        return request
    }

    private func streamHTTP(
        _ text: String, _ voiceID: String, _ model: String, _ key: String,
        yield: (Data) -> Void
    ) async throws {
        let (bytes, response) = try await session.bytes(for: httpRequest(text, voiceID, model, key))
        let status = (response as? HTTPURLResponse)?.statusCode
        guard status == 200 else {
            var body = Data()
            for try await byte in bytes {
                body.append(byte)
                if body.count >= 16_384 { break }
            }
            throw ElevenLabsErrors.error(status: status, body: body)
        }
        var chunk = Data()
        for try await byte in bytes {
            chunk.append(byte)
            if chunk.count >= 2_400 {  // 50 ms of audio
                yield(chunk)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        if !chunk.isEmpty { yield(chunk) }
    }

    private func streamDialogue(
        _ text: String, _ voiceID: String, _ model: String, _ key: String,
        yield: (Data) -> Void
    ) async throws {
        // `http` becomes `ws`, and `https` becomes `wss`.
        var components = URLComponents(string: "ws" + baseURL.dropFirst(4) + "/v1/text-to-dialogue/stream-input")!
        components.queryItems = [
            URLQueryItem(name: "model_id", value: model),
            URLQueryItem(name: "output_format", value: Self.outputFormat),
        ]
        var request = URLRequest(url: components.url!, timeoutInterval: Self.idleTimeout)
        request.setValue(key, forHTTPHeaderField: "xi-api-key")

        let socket = session.webSocketTask(with: request)
        socket.maximumMessageSize = 16 * 1024 * 1024
        socket.resume()
        defer { socket.cancel(with: .normalClosure, reason: nil) }

        try await withTaskCancellationHandler {
            // The server may refuse the key and close while we are still sending. Its
            // reason arrives as a message, so send failures are left to `receive`.
            do {
                for message in try Self.dialogueMessages(text: text, voiceID: voiceID) {
                    try await socket.send(.string(message))
                }
            } catch {}

            var receivedAudio = false
            while true {
                let message: URLSessionWebSocketTask.Message
                let watchdog = Task {
                    try await Task.sleep(for: .seconds(Self.idleTimeout))
                    socket.cancel(with: .goingAway, reason: nil)
                }
                do {
                    defer { watchdog.cancel() }
                    message = try await socket.receive()
                } catch {
                    try Task.checkCancellation()
                    if receivedAudio, socket.closeCode == .normalClosure { return }
                    if let status = (socket.response as? HTTPURLResponse)?.statusCode, status >= 400 {
                        throw ElevenLabsErrors.error(status: status, identifiers: [], message: nil)
                    }
                    throw SpeechError.network("The connection to ElevenLabs was lost.")
                }
                guard case .string(let json) = message else { continue }
                let event = Self.dialogueEvent(Data(json.utf8))
                if let audio = event.audio {
                    receivedAudio = true
                    yield(audio)
                }
                if let failure = event.failure { throw failure }
                if event.isFinal { return }
            }
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    /// Register the voice, send the whole text, then ask for the rest of the audio.
    static func dialogueMessages(text: String, voiceID: String) throws -> [String] {
        let messages: [[String: Any]] = [
            ["voices": [voiceID]],
            ["inputs": [["text": text, "voice_id": voiceID]]],
            ["close_socket": true],
        ]
        return try messages.map { String(decoding: try JSONSerialization.data(withJSONObject: $0), as: UTF8.self) }
    }

    struct DialogueEvent {
        var audio: Data?
        var isFinal = false
        var failure: SpeechError?
    }

    static func dialogueEvent(_ data: Data) -> DialogueEvent {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return DialogueEvent(failure: .rejected("sent a response this app does not understand."))
        }
        if let identifier = json["error"] as? String {
            return DialogueEvent(failure: ElevenLabsErrors.error(
                status: nil, identifiers: [identifier], message: json["message"] as? String))
        }
        return DialogueEvent(
            audio: (json["audio"] as? String).flatMap { Data(base64Encoded: $0) }.flatMap { $0.isEmpty ? nil : $0 },
            isFinal: json["is_final"] as? Bool == true
        )
    }
}
