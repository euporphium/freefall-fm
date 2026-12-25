import AVFoundation
import FreefallCore
import Observation
import ServiceManagement

/// The app's state and the actions on it, shared by the panel, menu and settings.
@MainActor @Observable
final class AppModel {
    let preferences = Preferences()
    let queue: SpeechQueue

    private(set) var voices: [Voice] = []
    private(set) var models = ElevenLabsProvider.builtInModels
    private(set) var isLoading = false
    private(set) var loadError: String?
    private(set) var keyError: String?
    private(set) var hotKeyError: String?
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var launchAtLoginNote: String?

    @ObservationIgnored private let keyStore: APIKeyStore
    @ObservationIgnored private let provider: ElevenLabsProvider
    @ObservationIgnored private let speakKey = GlobalHotKey(id: 1)
    @ObservationIgnored private let stopKey = GlobalHotKey(id: 2)
    /// What the speak shortcut does. Set once there is something to summon.
    @ObservationIgnored var summonAction: () -> Void = {}
    @ObservationIgnored private var previewPlayer: AVPlayer?
    @ObservationIgnored private var reload: Task<Void, Never>?

    init() {
        let keyStore = APIKeyStore()
        let provider = ElevenLabsProvider(apiKey: { try await keyStore.key() })
        let preferences = preferences
        self.keyStore = keyStore
        self.provider = provider
        queue = SpeechQueue(provider: provider, output: AudioPlayer()) {
            SpeechSettings(voiceID: preferences.voiceID, model: preferences.model)
        }
        speakKey.action = { [weak self] in self?.summonAction() }
        stopKey.action = { [weak self] in self?.stopSpeaking() }
        registerHotKeys()
        // Read the key now, so that any Keychain prompt appears at launch rather than
        // holding up the first message.
        Task { _ = try? await keyStore.key() }
    }

    func stopSpeaking() {
        previewPlayer?.pause()
        previewPlayer = nil
        queue.stop()
    }

    // MARK: API key, voices and models

    func apiKey() async -> String {
        (try? await keyStore.key()) ?? ""
    }

    func saveAPIKey(_ key: String) async {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key != (await apiKey()) else { return }
        keyError = await keyStore.save(key)
        await loadFromAccount()
    }

    /// Fetches the voices and models available to the stored key.
    func loadFromAccount() async {
        reload?.cancel()
        let task = Task {
            isLoading = true
            loadError = nil
            do {
                let voices = try await provider.voices()
                try Task.checkCancellation()
                self.voices = voices
            } catch {
                if Task.isCancelled { return }
                voices = []
                // Settings already asks for a key that is missing.
                let error = SpeechError.describing(error)
                loadError = error == .missingAPIKey ? nil : error.message
            }
            // A restricted key may be able to list voices but not models.
            if let fetched = try? await provider.models(), !Task.isCancelled, !fetched.isEmpty {
                models = withDefaultModel(fetched)
            }
            if !Task.isCancelled { isLoading = false }
        }
        reload = task
        await task.value
    }

    private func withDefaultModel(_ fetched: [SpeechModel]) -> [SpeechModel] {
        let fallback = ElevenLabsProvider.builtInModels[0]
        return fetched.contains { $0.id == fallback.id } ? fetched : [fallback] + fetched
    }

    /// Plays the selected voice's sample, which costs no credits. A voice without one
    /// speaks a test sentence instead.
    func previewVoice() {
        guard let voice = voices.first(where: { $0.id == preferences.voiceID }) else { return }
        stopSpeaking()
        if let url = voice.previewURL {
            previewPlayer = AVPlayer(url: url)
            previewPlayer?.play()
        } else {
            queue.submit("Hello, this is how I will sound in Freefall FM.")
        }
    }

    // MARK: Hot keys

    func setSpeakHotKey(_ combo: KeyCombo) {
        guard !combo.matches(preferences.stopHotKey) else { return }
        preferences.speakHotKey = combo
    }

    func setStopHotKey(_ combo: KeyCombo) {
        guard !combo.matches(preferences.speakHotKey) else { return }
        preferences.stopHotKey = combo
    }

    /// Frees both shortcuts while a new one is being recorded.
    func suspendHotKeys() {
        speakKey.unregister()
        stopKey.unregister()
    }

    func registerHotKeys() {
        let taken = [(speakKey, preferences.speakHotKey), (stopKey, preferences.stopHotKey)]
            .filter { !$0.0.register($0.1) }
            .map(\.1.display)
        hotKeyError = taken.isEmpty ? nil : "\(taken.joined(separator: " and ")) is not available. Choose another."
    }

    // MARK: Launch at login

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginNote = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLoginNote = error.localizedDescription
        }
        refreshLaunchAtLogin()
    }

    func refreshLaunchAtLogin() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
        if status == .requiresApproval {
            launchAtLoginNote = "Allow Freefall FM in System Settings, General, Login Items."
        }
    }
}
