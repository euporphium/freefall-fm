import FreefallCore
import Foundation
import Security

/// The ElevenLabs API key, which lives only in the login keychain. An actor, because a
/// keychain call can block on a system prompt and must not freeze the panel.
actor APIKeyStore {
    private let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "fm.freefall.FreefallFM",
        kSecAttrAccount as String: "elevenlabs-api-key",
    ]
    private var cached: String?

    /// Nil when no key is saved. Throws if one is there but macOS will not hand it over.
    func key() throws -> String? {
        if let cached { return cached }
        var lookup = query
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw SpeechError.keyAccessDenied }
        cached = String(decoding: data, as: UTF8.self)
        return cached
    }

    /// Saves the key, or removes it when empty. Returns a description of any failure.
    func save(_ key: String) -> String? {
        let status: OSStatus
        if key.isEmpty {
            status = SecItemDelete(query as CFDictionary)
        } else {
            let value = [kSecValueData as String: Data(key.utf8)]
            let update = SecItemUpdate(query as CFDictionary, value as CFDictionary)
            status = update == errSecItemNotFound
                ? SecItemAdd(query.merging(value) { $1 } as CFDictionary, nil)
                : update
        }
        guard status == errSecSuccess || (key.isEmpty && status == errSecItemNotFound) else {
            return SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)."
        }
        cached = key.isEmpty ? nil : key
        return nil
    }
}
