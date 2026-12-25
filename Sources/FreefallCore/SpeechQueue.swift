import Foundation
import Observation

/// Where synthesized audio goes.
@MainActor
public protocol AudioOutput: AnyObject {
    /// Plays the stream and returns once it has been heard in full. Throws if the stream
    /// fails or playback does.
    func play(_ audio: AsyncThrowingStream<Data, Error>, sampleRate: Double) async throws
    /// Silences playback at once.
    func stop()
}

public struct SpeechSettings: Sendable {
    public var voiceID: String
    public var model: String

    public init(voiceID: String, model: String) {
        self.voiceID = voiceID
        self.model = model
    }
}

/// Speaks messages one at a time, in the order submitted. A message that fails is dropped
/// and reported, and the queue carries on.
@MainActor @Observable
public final class SpeechQueue {
    public private(set) var isSpeaking = false
    public private(set) var queuedCount = 0
    /// The message being spoken, or the most recent one.
    public private(set) var lastLine = ""
    /// Why the latest failed message was dropped. Cleared by the next one that plays.
    public private(set) var failure: SpeechError?

    @ObservationIgnored private let provider: any SpeechProvider
    @ObservationIgnored private let output: any AudioOutput
    @ObservationIgnored private let settings: @MainActor () -> SpeechSettings
    @ObservationIgnored private var pending: [String] = []
    @ObservationIgnored private var worker: Task<Void, Never>?

    public init(
        provider: any SpeechProvider,
        output: any AudioOutput,
        settings: @escaping @MainActor () -> SpeechSettings
    ) {
        self.provider = provider
        self.output = output
        self.settings = settings
    }

    public func submit(_ text: String) {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        pending.append(message)
        queuedCount = pending.count
        if worker == nil {
            isSpeaking = true
            worker = Task { await run() }
        }
    }

    /// Stops the current speech and forgets everything waiting.
    public func stop() {
        worker?.cancel()
        worker = nil
        output.stop()
        pending.removeAll()
        queuedCount = 0
        isSpeaking = false
        failure = nil
    }

    /// Waits for everything submitted so far to finish.
    public func drain() async {
        while let worker { await worker.value }
    }

    // A cancelled worker must not touch state: `stop` has already reset it, and a newer
    // worker may be running.
    private func run() async {
        while !Task.isCancelled, !pending.isEmpty {
            let message = pending.removeFirst()
            queuedCount = pending.count
            lastLine = message
            do {
                try await speak(message)
                if Task.isCancelled { return }
                failure = nil
            } catch {
                if Task.isCancelled { return }
                failure = .describing(error)
            }
        }
        if Task.isCancelled { return }
        isSpeaking = false
        worker = nil
    }

    private func speak(_ message: String) async throws {
        // Read per message, so a change of voice or model applies to the next one.
        let current = settings()
        for part in TextSplitter.split(message, limit: provider.characterLimit(model: current.model)) {
            try Task.checkCancellation()
            let audio = provider.synthesize(text: part, voiceID: current.voiceID, model: current.model)
            try await output.play(audio, sampleRate: provider.sampleRate)
        }
    }
}
