import Carbon.HIToolbox
import FreefallCore
import Foundation
import Observation

/// A global shortcut, in the terms Carbon registers it.
struct KeyCombo: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    /// The key's name, captured when recorded.
    var key: String

    static let defaultSpeak = KeyCombo(
        keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey | cmdKey), key: "Space")

    static let defaultStop = KeyCombo(
        keyCode: UInt32(kVK_ANSI_Period), modifiers: UInt32(controlKey | optionKey | cmdKey), key: ".")

    func matches(_ other: KeyCombo) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    var display: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + key
    }
}

/// Settings that are not secret. Changes are written immediately and read when next used.
@MainActor @Observable
final class Preferences {
    var voiceID: String {
        didSet { defaults.set(voiceID, forKey: "voiceID") }
    }
    var model: String {
        didSet { defaults.set(model, forKey: "model") }
    }
    var speakHotKey: KeyCombo {
        didSet { save(speakHotKey, "speakHotKey") }
    }
    var stopHotKey: KeyCombo {
        didSet { save(stopHotKey, "stopHotKey") }
    }

    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        voiceID = defaults.string(forKey: "voiceID") ?? ""
        model = defaults.string(forKey: "model") ?? ElevenLabsProvider.defaultModel
        speakHotKey = Self.combo(defaults, "speakHotKey") ?? .defaultSpeak
        stopHotKey = Self.combo(defaults, "stopHotKey") ?? .defaultStop
    }

    private func save(_ combo: KeyCombo, _ key: String) {
        defaults.set(try? JSONEncoder().encode(combo), forKey: key)
    }

    private static func combo(_ defaults: UserDefaults, _ key: String) -> KeyCombo? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) }
    }
}
