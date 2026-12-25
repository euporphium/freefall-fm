import AppKit

/// The menu bar item: the app's only presence besides the panel.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel: NSPanel
    private let model: AppModel
    private let openSettings: () -> Void

    private let showHide = NSMenuItem(title: "", action: #selector(togglePanel), keyEquivalent: "")
    private let stop = NSMenuItem(title: "Stop Speaking", action: #selector(stopSpeaking), keyEquivalent: "")

    init(panel: NSPanel, model: AppModel, openSettings: @escaping () -> Void) {
        self.panel = panel
        self.model = model
        self.openSettings = openSettings
        super.init()

        let image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Freefall FM")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.setAccessibilityTitle("Freefall FM")

        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        let quit = NSMenuItem(title: "Quit Freefall FM", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let menu = NSMenu()
        for entry in [settings, showHide, stop, .separator(), quit] {
            if entry.action != quit.action { entry.target = self }
            menu.addItem(entry)
        }
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        showHide.title = panel.isVisible ? "Hide Panel" : "Show Panel"
        stop.toolTip = "Shortcut: \(model.preferences.stopHotKey.display)"
        stop.badge = NSMenuItemBadge(string: model.preferences.stopHotKey.display)
    }

    @objc private func showSettings() { openSettings() }

    @objc private func togglePanel() {
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    @objc private func stopSpeaking() { model.stopSpeaking() }
}
