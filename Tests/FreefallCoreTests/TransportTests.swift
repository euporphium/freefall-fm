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
