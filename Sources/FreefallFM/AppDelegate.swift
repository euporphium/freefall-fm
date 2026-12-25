import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var statusMenu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        let panel = PanelWindow.make(
            contentViewController: NSHostingController(rootView: PanelView(queue: model.queue))
        )
        let settings = SettingsWindow(model: model)
        statusMenu = StatusMenu(panel: panel, model: model) { settings.show() }
        // Show without stealing focus from whatever the user is doing.
        panel.orderFrontRegardless()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
