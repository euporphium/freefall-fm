import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var panel: NSPanel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        let panel = PanelWindow.make(
            contentViewController: NSHostingController(rootView: PanelView(model: model))
        )
        self.panel = panel
        // Show without stealing focus from whatever the user is doing.
        panel.orderFrontRegardless()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
