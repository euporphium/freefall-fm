import Foundation
import Synchronization
@testable import FreefallCore

/// A provider with no network. The "audio" it produces is the text itself, so the fake
/// output can tell what it was asked to play.
final class FakeProvider: SpeechProvider {
    struct Request: Equatable {
        let text, voiceID, model: String
    }

    let sampleRate: Double = 24_000
    let limit: Int
    private let failures: [String: SpeechError]
    private let log = Mutex<[Request]>([])

    init(limit: Int = 1_000, failures: [String: SpeechError] = [:]) {
        self.limit = limit
        self.failures = failures
    }

    var requests: [Request] { log.withLock { $0 } }

    func voices() async throws -> [Voice] { [] }
    func characterLimit(model: String) -> Int { limit }

    func synthesize(text: String, voiceID: String, model: String) -> AsyncThrowingStream<Data, Error> {
        log.withLock { $0.append(Request(text: text, voiceID: voiceID, model: model)) }
        return AsyncThrowingStream { continuation in
            if let failure = failures[text] {
                continuation.finish(throwing: failure)
            } else {
                continuation.yield(Data(text.utf8))
                continuation.finish()
            }
        }
    }
}

@MainActor
final class FakeOutput: AudioOutput {
    /// When true, each playback lasts until `finishCurrent()`.
    var holds = false
    private(set) var started: [String] = []
    private(set) var finished: [String] = []
    private(set) var playing = 0
    private(set) var mostAtOnce = 0
    private(set) var stopCount = 0
    private var release: CheckedContinuation<Void, Never>?

    func play(_ audio: AsyncThrowingStream<Data, Error>, sampleRate: Double) async throws {
        var data = Data()
        for try await chunk in audio { data += chunk }
        let text = String(decoding: data, as: UTF8.self)
        started.append(text)
        playing += 1
        mostAtOnce = max(mostAtOnce, playing)
        defer { playing -= 1 }
        if holds {
            await withCheckedContinuation { release = $0 }
            try Task.checkCancellation()
        } else {
            await Task.yield()
        }
        finished.append(text)
    }

    func stop() {
        stopCount += 1
        finishCurrent()
    }

    func finishCurrent() {
        release?.resume()
        release = nil
    }

    /// Waits until `count` playbacks have begun.
    func waitForStarts(_ count: Int) async {
        while started.count < count { await Task.yield() }
    }
}

@MainActor
func makeQueue(
    _ provider: FakeProvider, _ output: FakeOutput,
    settings: @escaping @MainActor () -> SpeechSettings = { SpeechSettings(voiceID: "voice", model: "model") }
) -> SpeechQueue {
    SpeechQueue(provider: provider, output: output, settings: settings)
}
