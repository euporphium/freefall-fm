import Foundation
import Testing
@testable import FreefallCore

/// Response shapes and request building. Nothing here touches the network.
struct ElevenLabsTests {
    @Test(arguments: [
        (401, #"{"detail":{"type":"authentication_error","code":"unauthorized","message":"Invalid API key","status":"invalid_api_key"}}"#,
         SpeechError.invalidAPIKey),
        (401, #"{"detail":{"status":"quota_exceeded","message":"You have 0 credits left."}}"#, .quotaExceeded),
        (402, #"{"detail":{"type":"payment_required","code":"insufficient_credits","message":"Not enough."}}"#, .quotaExceeded),
        (401, #"{"detail":{"status":"missing_permissions","message":"Needs voices_read."}}"#,
         .permissionDenied("Needs voices_read.")),
        (404, #"{"detail":{"type":"not_found","code":"voice_not_found","message":"No such voice."}}"#,
         .voiceUnavailable("No such voice.")),
        (402, #"{"detail":{"type":"payment_required","message":"Upgrade to use library voices."}}"#,
         .rejected("Upgrade to use library voices.")),
        (429, #"{"detail":{"code":"rate_limit_exceeded","message":"Slow down."}}"#, .rateLimited),
        (422, #"{"detail":[{"loc":["body"],"msg":"field required","type":"missing"}]}"#, .rejected("field required")),
        (503, "<html>Bad gateway</html>", .serviceUnavailable),
        (400, "", .rejected("request failed (HTTP 400).")),
    ])
    func httpErrors(status: Int, body: String, expected: SpeechError) {
        #expect(ElevenLabsErrors.error(status: status, body: Data(body.utf8)) == expected)
    }

    @Test func socketAudioAndCompletionMessages() {
        let chunk = ElevenLabsProvider.dialogueEvent(Data(#"{"audio":"AAEC","alignment":null}"#.utf8))
        #expect(chunk.audio == Data([0, 1, 2]))
        #expect(!chunk.isFinal && chunk.failure == nil)

        let turn = ElevenLabsProvider.dialogueEvent(Data(#"{"is_final_audio_for_turn":true}"#.utf8))
        #expect(turn.audio == nil && !turn.isFinal && turn.failure == nil)

        #expect(ElevenLabsProvider.dialogueEvent(Data(#"{"is_final":true}"#.utf8)).isFinal)
    }

    /// Both bodies were captured from the live service.
    @Test func socketAuthenticationErrors() {
        for body in [
            #"{"message":"Invalid API key","error":"invalid_api_key","code":1008}"#,
            #"{"message":"No authentication provided.","error":"authentication_required","code":1008}"#,
        ] {
            #expect(ElevenLabsProvider.dialogueEvent(Data(body.utf8)).failure == .invalidAPIKey)
        }
    }

    @Test func socketMessagesRegisterTheVoiceThenSendTextThenClose() throws {
        let messages = try ElevenLabsProvider.dialogueMessages(text: "Say \"hi\"", voiceID: "v1")
            .map { try JSONSerialization.jsonObject(with: Data($0.utf8)) as! NSDictionary }
        #expect(messages == [
            ["voices": ["v1"]],
            ["inputs": [["text": "Say \"hi\"", "voice_id": "v1"]]],
            ["close_socket": true],
        ])
    }

    @Test func onlyRealTimeDialogueModelsUseTheSocket() {
        #expect(ElevenLabsProvider.usesDialogueSocket(ElevenLabsProvider.defaultModel))
        #expect(!ElevenLabsProvider.usesDialogueSocket("eleven_flash_v2_5"))
        #expect(!ElevenLabsProvider.usesDialogueSocket("eleven_v4"))
    }

    @Test func httpRequestCarriesTheKeyOnlyInItsHeader() throws {
        let provider = ElevenLabsProvider(apiKey: { nil })
        let request = try provider.httpRequest("Hello", "abc123", "eleven_flash_v2_5", "secret")
        #expect(request.url?.absoluteString
            == "https://api.elevenlabs.io/v1/text-to-speech/abc123/stream?output_format=pcm_24000")
        #expect(request.value(forHTTPHeaderField: "xi-api-key") == "secret")
        #expect(!String(decoding: request.httpBody!, as: UTF8.self).contains("secret"))
    }

    @Test func aMissingKeyOrVoiceFailsBeforeAnyRequest() async {
        for (key, voice, expected) in [
            (nil, "v", SpeechError.missingAPIKey),
            ("", "v", .missingAPIKey),
            ("key", "", .noVoiceSelected),
        ] as [(String?, String, SpeechError)] {
            let provider = ElevenLabsProvider(apiKey: { key })
            await #expect(throws: expected) {
                for try await _ in provider.synthesize(text: "hi", voiceID: voice, model: "eleven_v4_turbo") {}
            }
        }
    }
}

struct PCM16DecoderTests {
    @Test func carriesASampleSplitAcrossChunks() {
        var decoder = PCM16Decoder()
        #expect(decoder.samples(from: Data([0x00, 0x40, 0x00])) == [0.5])
        #expect(decoder.samples(from: Data([0x80])) == [-1])
        #expect(decoder.samples(from: Data()) == [])
    }
}
