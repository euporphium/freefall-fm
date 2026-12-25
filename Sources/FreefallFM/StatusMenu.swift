import AppKit
import Carbon.HIToolbox
import FreefallCore

/// The menu bar item: the app's only permanent presence.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let model: AppModel
    private let speak: () -> Void
    private let openSettings: () -> Void

    private let state = NSMenuItem(title: "Idle", action: nil, keyEquivalent: "")
    private let speakItem = NSMenuItem(title: "Speak…", action: #selector(showInput), keyEquivalent: "")
    private let stop = NSMenuItem(title: "Stop Speaking", action: #selector(stopSpeaking), keyEquivalent: "")

    init(model: AppModel, speak: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.model = model
        self.speak = speak
        self.openSettings = openSettings
        super.init()

        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        let quit = NSMenuItem(title: "Quit Freefall FM", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let menu = NSMenu()
        for entry in [state, .separator(), speakItem, stop, settings, .separator(), quit] {
            if entry.action != nil, entry.action != quit.action { entry.target = self }
            menu.addItem(entry)
        }
        menu.delegate = self
        item.menu = menu
    }

    /// The icon's shape says whether it is idle, speaking or in error.
    func show(_ status: SpeechStatus) {
        let symbol = switch status.kind {
        case .speaking: "speaker.wave.2.fill"
        case .failed: "exclamationmark.triangle.fill"
        case .ready, .spoken, .stopped: "waveform"
        }
        let description = "Freefall FM, \(status.title)"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: description)
        image?.isTemplate = true
        item.button?.image = image
        item.button?.setAccessibilityTitle(description)
        item.button?.toolTip = description
        state.title = status.title
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        speakItem.show(model.preferences.speakHotKey)
        stop.show(model.preferences.stopHotKey)
    }

    @objc private func showInput() {
        // After the menu has closed, or closing it would take the keyboard back.
        Task { speak() }
    }

    @objc private func showSettings() { openSettings() }

    @objc private func stopSpeaking() { model.stopSpeaking() }
}

private extension NSMenuItem {
    /// Shows a global shortcut the way the menu shows its own.
    func show(_ combo: KeyCombo) {
        let named: [String: Int] = [
            "Space": 0x20, "↩": 0x0D, "⇥": 0x09, "⌫": 0x08,
            "←": NSLeftArrowFunctionKey, "→": NSRightArrowFunctionKey,
            "↑": NSUpArrowFunctionKey, "↓": NSDownArrowFunctionKey,
        ]
        let functionKey = combo.key.count > 1 && combo.key.hasPrefix("F") ? Int(combo.key.dropFirst()) : nil
        let code = named[combo.key] ?? functionKey.map { NSF1FunctionKey + $0 - 1 }
        keyEquivalent = code.flatMap(UnicodeScalar.init).map { String($0) } ?? combo.key.lowercased()

        let flags: [(Int, NSEvent.ModifierFlags)] = [
            (controlKey, .control), (optionKey, .option), (shiftKey, .shift), (cmdKey, .command),
        ]
        keyEquivalentModifierMask = flags.reduce(into: []) { mask, flag in
            if combo.modifiers & UInt32(flag.0) != 0 { mask.insert(flag.1) }
        }
    }
}
