import Foundation

public struct Voice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let previewURL: URL?

    public init(id: String, name: String, previewURL: URL? = nil) {
        self.id = id
        self.name = name
        self.previewURL = previewURL
    }
}

/// A text-to-speech service.
public protocol SpeechProvider: Sendable {
    /// Sample rate of the audio `synthesize` produces: 16-bit little-endian mono PCM.
    var sampleRate: Double { get }

    func voices() async throws -> [Voice]

    /// The most characters one `synthesize` call accepts with this model.
    func characterLimit(model: String) -> Int

    /// Streams audio for `text` as it is generated. Ending the iteration early, or
    /// cancelling the consuming task, abandons the request.
    func synthesize(text: String, voiceID: String, model: String) -> AsyncThrowingStream<Data, Error>
}
