import Foundation
import Testing
@testable import FreefallCore

/// The real ElevenLabs client against a local server, over both transports.
@Suite(.timeLimit(.minutes(1)))
struct TransportTests {
    private func audio(from server: LoopbackServer, model: String) async throws -> Data {
        let provider = ElevenLabsProvider(apiKey: { "test-key" }, baseURL: server.baseURL)
        var audio = Data()
        for try await chunk in provider.synthesize(text: "Hello", voiceID: "v1", model: model) { audio += chunk }
        return audio
    }

    @Test func dialogueSocketDeliversAudioUntilFinal() async throws {
        let server = try await LoopbackServer(.socket(replies: [
            #"{"audio":"AAEC"}"#,
            #"{"is_final_audio_for_turn":true}"#,
            #"{"audio":"AwQF"}"#,
            #"{"is_final":true}"#,
        ]))

        #expect(try await audio(from: server, model: "eleven_v4_turbo") == Data([0, 1, 2, 3, 4, 5]))
        #expect(server.received.count == 3)
        #expect(server.received.first?.contains("v1") == true)
        #expect(server.received.dropFirst().first?.contains("Hello") == true)
    }

    @Test func dialogueSocketErrorMessageFailsTheRequest() async throws {
        let server = try await LoopbackServer(.socket(replies: [
            #"{"message":"Out of credits.","error":"quota_exceeded","code":1008}"#
        ]))

        await #expect(throws: SpeechError.quotaExceeded) {
            _ = try await audio(from: server, model: "eleven_v4_turbo")
        }
    }

    @Test func httpStreamDeliversAllTheAudio() async throws {
        let body = Data((0..<6_001).map { UInt8($0 % 251) })
        let server = try await LoopbackServer(.http(status: "200 OK", body: body))

        #expect(try await audio(from: server, model: "eleven_flash_v2_5") == body)
        #expect(server.received.first?.hasPrefix("POST /v1/text-to-speech/v1/stream?output_format=pcm_24000") == true)
    }

    @Test func httpErrorBodyIsReported() async throws {
        let server = try await LoopbackServer(.http(
            status: "404 Not Found",
            body: Data(#"{"detail":{"code":"voice_not_found","message":"Gone."}}"#.utf8)))

        await #expect(throws: SpeechError.voiceUnavailable("Gone.")) {
            _ = try await audio(from: server, model: "eleven_flash_v2_5")
        }
    }

    @Test func voicesAreDecodedAndSortedByName() async throws {
        let server = try await LoopbackServer(.http(status: "200 OK", body: Data(#"""
            {"voices":[{"voice_id":"b","name":"Zed","preview_url":null},
                       {"voice_id":"a","name":"Amy","preview_url":"https://example.com/a.mp3"}],
             "has_more":false,"total_count":2,"next_page_token":null}
            """#.utf8)))
        let provider = ElevenLabsProvider(apiKey: { "test-key" }, baseURL: server.baseURL)

        let voices = try await provider.voices()

        #expect(voices.map(\.name) == ["Amy", "Zed"])
        #expect(voices.first?.previewURL?.absoluteString == "https://example.com/a.mp3")
        #expect(server.received.first?.contains("GET /v2/voices?page_size=100") == true)
    }

    @Test func modelsAreFilteredToSpeechAndCarryTheirLimits() async throws {
        let server = try await LoopbackServer(.http(status: "200 OK", body: Data(#"""
            [{"model_id":"eleven_v4_turbo","name":"Turbo","can_do_text_to_speech":true,
              "maximum_text_length_per_request":1234},
             {"model_id":"sts_only","name":"Changer","can_do_text_to_speech":false}]
            """#.utf8)))
        let provider = ElevenLabsProvider(apiKey: { "test-key" }, baseURL: server.baseURL)

        #expect(try await provider.models().map(\.id) == ["eleven_v4_turbo"])
        #expect(provider.characterLimit(model: "eleven_v4_turbo") == 1234)
    }

    @Test func anUnreachableServerIsANetworkError() async {
        let provider = ElevenLabsProvider(apiKey: { "test-key" }, baseURL: "http://127.0.0.1:1")
        do {
            for try await _ in provider.synthesize(text: "Hi", voiceID: "v", model: "eleven_flash_v2_5") {}
            Issue.record("expected a failure")
        } catch {
            guard case .network = SpeechError.describing(error) else {
                Issue.record("expected a network error, got \(error)")
                return
            }
        }
    }
}
