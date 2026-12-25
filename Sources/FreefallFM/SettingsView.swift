import Carbon.HIToolbox
import FreefallCore
import SwiftUI

struct SettingsView: View {
    let model: AppModel

    @State private var apiKey = ""
    /// The field must not be saved before the stored key has been read into it.
    @State private var keyLoaded = false
    @State private var save: Task<Void, Never>?

    var body: some View {
        @Bindable var preferences = model.preferences
        Form {
            Section("ElevenLabs") {
                SecureField(text: $apiKey, prompt: Text("Paste your key")) {
                    Text("API key")
                    Text("Stored in your Keychain")
                }
                .onSubmit { commitKey() }
                .onChange(of: apiKey) { commitKey(after: .seconds(1)) }
                .disabled(!keyLoaded)
                if let error = model.keyError { warning(error) }

                LabeledContent("Voice") {
                    if model.isLoading {
                        ProgressView().controlSize(.small)
                    } else if model.voices.contains(where: { $0.id == preferences.voiceID }) {
                        Button("Preview Voice", systemImage: "play.fill") { model.previewVoice() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .help("Preview Voice")
                    }
                    Picker("Voice", selection: $preferences.voiceID) {
                        Text("Choose a voice").tag("")
                        ForEach(model.voices) { Text($0.name).tag($0.id) }
                        if !preferences.voiceID.isEmpty, !model.voices.contains(where: { $0.id == preferences.voiceID }) {
                            Text("Saved voice (\(preferences.voiceID))").tag(preferences.voiceID)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                if let error = model.loadError {
                    HStack {
                        warning(error)
                        Spacer()
                        Button("Reload Voices") { Task { await model.loadFromAccount() } }
                            .controlSize(.small)
                    }
                }

                Picker("Model", selection: $preferences.model) {
                    ForEach(model.models) { Text($0.name).tag($0.id) }
                    if !model.models.contains(where: { $0.id == preferences.model }) {
                        Text(preferences.model).tag(preferences.model)
                    }
                }
            }

            Section("General") {
                LabeledContent("Speak") {
                    HotKeyRecorder(
                        model: model, name: "Speak", combo: preferences.speakHotKey, record: model.setSpeakHotKey)
                }
                LabeledContent("Stop speaking") {
                    HotKeyRecorder(
                        model: model, name: "Stop speaking", combo: preferences.stopHotKey, record: model.setStopHotKey)
                }
                if let error = model.hotKeyError { warning(error) }
                Toggle("Launch at login", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }))
                if let text = model.launchAtLoginNote { warning(text) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            apiKey = await model.apiKey()
            keyLoaded = true
            model.refreshLaunchAtLogin()
            await model.loadFromAccount()
        }
        .onDisappear { commitKey() }
    }

    /// Saves the key, optionally once typing has paused.
    private func commitKey(after delay: Duration = .zero) {
        guard keyLoaded else { return }
        save?.cancel()
        let key = apiKey
        save = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await model.saveAPIKey(key)
        }
    }

    private func warning(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .foregroundStyle(.orange)
        .accessibilityElement(children: .combine)
    }
}

/// Click, then press the new shortcut. Escape cancels.
private struct HotKeyRecorder: View {
    let model: AppModel
    let name: String
    let combo: KeyCombo
    let record: (KeyCombo) -> Void

    @State private var monitor: Any?

    var body: some View {
        Button(monitor == nil ? combo.display : "Press shortcut…") {
            monitor == nil ? start() : finish()
        }
        .accessibilityLabel("\(name) shortcut")
        .accessibilityValue(combo.display)
        .onDisappear { if monitor != nil { finish() } }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if monitor != nil { finish() }
        }
    }

    private func start() {
        model.suspendHotKeys()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                finish()
            } else if let new = KeyCombo(event),
                      ![model.preferences.speakHotKey, model.preferences.stopHotKey]
                          .contains(where: { new.matches($0) && !$0.matches(combo) }) {
                record(new)
                finish()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func finish() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        model.registerHotKeys()
    }
}

private extension KeyCombo {
    /// Requires ⌘, ⌥ or ⌃, so that ordinary typing cannot become a global shortcut.
    init?(_ event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.isDisjoint(with: [.command, .option, .control]) else { return nil }
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.shift) { modifiers |= shiftKey }

        let named = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        let name = named[Int(event.keyCode)] ?? event.characters(byApplyingModifiers: [])?.uppercased()
        guard let name, !name.isEmpty else { return nil }
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(modifiers), key: name)
    }
}
