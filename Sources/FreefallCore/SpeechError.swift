import Foundation

/// Why a message could not be spoken, in words fit to show on screen.
public enum SpeechError: Error, Equatable, Sendable {
    case missingAPIKey
    case keyAccessDenied
    case invalidAPIKey
    case noVoiceSelected
    case quotaExceeded
    case rateLimited
    case permissionDenied(String)
    case voiceUnavailable(String)
    case network(String)
    case serviceUnavailable
    case rejected(String)
    case audio(String)

    public var message: String {
        switch self {
        case .missingAPIKey: "No ElevenLabs API key. Add one in Settings."
        case .keyAccessDenied: "macOS did not allow reading the API key from your Keychain."
        case .invalidAPIKey: "ElevenLabs rejected the API key. Check it in Settings."
        case .noVoiceSelected: "No voice selected. Choose one in Settings."
        case .quotaExceeded: "ElevenLabs credits are used up."
        case .rateLimited: "ElevenLabs is busy (too many requests)."
        case .permissionDenied(let detail): "The API key is not allowed to do this. \(detail)"
        case .voiceUnavailable(let detail): "That voice cannot be used. \(detail)"
        case .network(let detail): "Network problem. \(detail)"
        case .serviceUnavailable: "ElevenLabs is having trouble right now."
        case .rejected(let detail): "ElevenLabs: \(detail)"
        case .audio(let detail): "Could not play audio. \(detail)"
        }
    }

    /// Plain words for any error that can come out of synthesis or playback.
    public static func describing(_ error: Error) -> SpeechError {
        switch error {
        case let error as SpeechError: error
        case let error as URLError: .network(error.localizedDescription)
        default: .rejected(error.localizedDescription)
        }
    }
}
