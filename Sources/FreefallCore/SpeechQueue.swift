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
///
/// A *batch* runs from a message submitted while idle until the queue is empty again. A
/// failure stays reported until the next batch, so that a later message playing fine
/// cannot hide that an earlier one was never heard.
@MainActor @Observable
public final class SpeechQueue {
    public private(set) var isSpeaking = false
    public private(set) var queuedCount = 0
    /// The message being spoken, or the most recent one.
    public private(set) var lastLine = ""
    /// Why the latest failed message of this batch was dropped. Cleared by the next batch,
    /// by `stop` and by `dismissFailure`.
    public private(set) var failure: SpeechError?
    /// The message `failure` is about.
    public private(set) var failedMessage = ""
    /// How the last batch ended. Nil before the first one, and after one with a failure.
    public private(set) var lastEnd: BatchEnd?

    public enum BatchEnd: Sendable { case spoken, stopped }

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
        if worker == nil {
            failure = nil
            lastEnd = nil
            lastLine = message
            isSpeaking = true
            // The first message is not "queued", even before the worker gets to it.
            worker = Task { await run(startingWith: message) }
        } else {
            pending.append(message)
            queuedCount = pending.count
        }
    }

    /// Stops the current speech and forgets everything waiting.
    public func stop() {
        worker?.cancel()
        worker = nil
        output.stop()
        pending.removeAll()
        queuedCount = 0
        if isSpeaking { lastEnd = .stopped }
        isSpeaking = false
        failure = nil
    }

    public func dismissFailure() {
        failure = nil
    }

    /// Waits for everything submitted so far to finish.
    public func drain() async {
        while let worker { await worker.value }
    }

    // A cancelled worker must not touch state: `stop` has already reset it, and a newer
    // worker may be running.
    private func run(startingWith first: String) async {
        var next: String? = first
        while !Task.isCancelled, let message = next {
            lastLine = message
            do {
                try await speak(message)
            } catch {
                if Task.isCancelled { return }
                failure = .describing(error)
                failedMessage = message
            }
            if Task.isCancelled { return }
            next = pending.isEmpty ? nil : pending.removeFirst()
            queuedCount = pending.count
        }
        if Task.isCancelled { return }
        lastEnd = failure == nil ? .spoken : nil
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
