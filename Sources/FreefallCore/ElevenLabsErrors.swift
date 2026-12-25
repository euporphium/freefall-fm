import Foundation

/// Maps ElevenLabs error responses to `SpeechError`.
///
/// HTTP errors look like `{"detail": {"type", "code", "status", "message"}}`, or, for
/// validation failures, `{"detail": [{"msg"}]}`. The WebSocket sends
/// `{"error", "message", "code"}` and then closes.
enum ElevenLabsErrors {
    static func error(status: Int?, body: Data) -> SpeechError {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        var identifiers: [String] = []
        var message: String?

        if let detail = json?["detail"] as? [String: Any] {
            identifiers = [detail["status"], detail["code"], detail["type"]].compactMap { $0 as? String }
            message = detail["message"] as? String
        } else if let detail = json?["detail"] as? [[String: Any]] {
            message = detail.first?["msg"] as? String
        } else if let detail = json?["detail"] as? String {
            message = detail
        }
        return error(status: status, identifiers: identifiers, message: message)
    }

    static func error(status: Int?, identifiers: [String], message: String?) -> SpeechError {
        let text = String((message ?? "").prefix(160))
        func has(_ candidates: String...) -> Bool { candidates.contains(where: identifiers.contains) }

        // Specific identifiers come first: several arrive with a 401 that does not mean a bad key.
        if has("quota_exceeded", "insufficient_credits") { return .quotaExceeded }
        if has("missing_permissions", "insufficient_permissions") { return .permissionDenied(text) }
        if has("voice_not_found", "voice_access_denied") { return .voiceUnavailable(text) }
        if has("rate_limit_exceeded", "concurrent_limit_exceeded", "too_many_concurrent_requests", "system_busy") {
            return .rateLimited
        }
        if has("invalid_api_key", "missing_api_key", "authentication_required") { return .invalidAPIKey }

        switch status {
        case 401: return .invalidAPIKey
        case 403: return .permissionDenied(text)
        case 429: return .rateLimited
        case let code? where code >= 500: return .serviceUnavailable
        default:
            if !text.isEmpty { return .rejected(text) }
            return .rejected(status.map { "request failed (HTTP \($0))." } ?? "request failed.")
        }
    }
}
