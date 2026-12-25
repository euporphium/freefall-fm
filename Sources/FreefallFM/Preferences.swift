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

    static let defaultStop = KeyCombo(
        keyCode: UInt32(kVK_ANSI_Period), modifiers: UInt32(controlKey | optionKey | cmdKey), key: ".")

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
    var stopHotKey: KeyCombo {
        didSet { defaults.set(try? JSONEncoder().encode(stopHotKey), forKey: "stopHotKey") }
    }

    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        voiceID = defaults.string(forKey: "voiceID") ?? ""
        model = defaults.string(forKey: "model") ?? ElevenLabsProvider.defaultModel
        stopHotKey = defaults.data(forKey: "stopHotKey")
            .flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? .defaultStop
    }
}
