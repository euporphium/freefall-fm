import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var overlay: Overlay?
    private var statusMenu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        let overlay = Overlay(queue: model.queue) { [model] in model.stopSpeaking() }
        self.overlay = overlay
        model.summonAction = { overlay.summon() }
        let settings = SettingsWindow(model: model)
        let statusMenu = StatusMenu(model: model, speak: { overlay.summon() }, openSettings: { settings.show() })
        self.statusMenu = statusMenu
        overlay.onStatusChange = { statusMenu.show($0) }
        // Nothing is on screen by default, so a first run has to say where to start.
        if model.preferences.voiceID.isEmpty { settings.show() }
    }

    /// Opening the app again, from Finder or Spotlight, brings up the input.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        overlay?.summon()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
