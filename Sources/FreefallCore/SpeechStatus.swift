/// What the app is doing, in the words shown on screen and exposed to accessibility.
///
/// Whoever reads it may only have a screenshot, so every title starts with one of three
/// words: "Idle", "Speaking" or "Error".
public struct SpeechStatus: Equatable, Sendable {
    public enum Kind: Sendable { case ready, speaking, spoken, stopped, failed }

    public let kind: Kind
    public let title: String
    /// The line concerned, or why it was not spoken. Empty when there is nothing to add.
    public let detail: String
}

extension SpeechQueue {
    public var status: SpeechStatus {
        // The reason comes first, so that truncating a long message cannot hide it.
        let error = failure.map { "\($0.message) Not spoken: “\(failedMessage)”" }
        if isSpeaking {
            var title = "Speaking"
            if queuedCount > 0 { title += " · \(queuedCount) queued" }
            if error != nil { title += " · 1+ failed" }
            return SpeechStatus(kind: .speaking, title: title, detail: error ?? lastLine)
        }
        if let error { return SpeechStatus(kind: .failed, title: "Error", detail: error) }
        return switch lastEnd {
        case .spoken: SpeechStatus(kind: .spoken, title: "Idle · Spoken", detail: lastLine)
        case .stopped: SpeechStatus(kind: .stopped, title: "Idle · Stopped", detail: lastLine)
        case nil: SpeechStatus(kind: .ready, title: "Idle", detail: "")
        }
    }
}
