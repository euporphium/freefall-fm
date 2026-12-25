import AVFoundation

/// Plays streamed PCM through the default output device, starting as soon as the first
/// fraction of a second has arrived.
@MainActor
public final class AudioPlayer: AudioOutput {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    /// Buffers scheduled but not yet heard, for the current playback only.
    private var outstanding = 0
    private var playback = 0
    /// Calls to `play` that have not returned, including ones being cancelled.
    private var activePlays = 0
    private var idleShutdown: Task<Void, Never>?

    /// Audio gathered before starting, to ride out gaps between network chunks.
    private let prebuffer = 0.15

    public init() {
        engine.attach(node)
    }

    public func play(_ audio: AsyncThrowingStream<Data, Error>, sampleRate: Double) async throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            throw SpeechError.audio("Unsupported sample rate.")
        }
        idleShutdown?.cancel()
        stop()
        let current = playback
        engine.connect(node, to: engine.mainMixerNode, format: format)
        activePlays += 1
        defer {
            activePlays -= 1
            scheduleIdleShutdown()
        }
        do {
            try await stream(audio, format: format, playback: current)
        } catch {
            // Silence what was already buffered, unless a newer playback owns the node.
            if current == playback { stop() }
            throw error
        }
    }

    private func stream(
        _ audio: AsyncThrowingStream<Data, Error>, format: AVAudioFormat, playback current: Int
    ) async throws {
        let sampleRate = format.sampleRate
        var decoder = PCM16Decoder()
        var frames = 0
        var started = false

        for try await chunk in audio {
            try Task.checkCancellation()
            let samples = decoder.samples(from: chunk)
            guard !samples.isEmpty else { continue }
            schedule(samples, format: format, playback: current)
            frames += samples.count
            if !started, Double(frames) >= sampleRate * prebuffer {
                try start()
                started = true
            } else if started, !engine.isRunning {
                throw SpeechError.audio("The audio device changed.")
            }
        }
        try Task.checkCancellation()
        guard frames > 0 else { throw SpeechError.audio("No audio was received.") }
        if !started { try start() }

        // Never wait much longer than the audio lasts, so a lost device cannot stall the queue.
        let deadline = ContinuousClock.now + .seconds(Double(frames) / sampleRate + 5)
        while outstanding > 0, current == playback {
            guard engine.isRunning, ContinuousClock.now < deadline else {
                throw SpeechError.audio("The audio device changed.")
            }
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    public func stop() {
        playback += 1
        outstanding = 0
        node.stop()
    }

    private func start() throws {
        if !engine.isRunning {
            do { try engine.start() } catch { throw SpeechError.audio(error.localizedDescription) }
        }
        node.play()
    }

    private func schedule(_ samples: [Float], format: AVAudioFormat, playback current: Int) {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0]
        else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        outstanding += 1
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.playback == current else { return }
                self.outstanding -= 1
            }
        }
    }

    /// Releases the output device once nothing has played for a while.
    private func scheduleIdleShutdown() {
        idleShutdown?.cancel()
        idleShutdown = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, self.activePlays == 0 else { return }
            self.node.stop()
            self.engine.stop()
        }
    }
}
