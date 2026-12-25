import AppKit

/// Everything about how the floating panel behaves as a *window* lives in this file,
/// so it is cheap to change after testing against a particular input source.
///
/// Current configuration: a conventional, *activating* panel. Clicking it brings the app
/// forward and makes the panel key, like any app window, so synthetic keystrokes have an
/// ordinary key window to land in. If an input source turns out to need the other
/// flavour, add `.nonactivatingPanel` to `styleMask`.
@MainActor
enum PanelWindow {
    static let styleMask: NSWindow.StyleMask = [.titled, .utilityWindow]
    static let level: NSWindow.Level = .floating
    static let collectionBehavior: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle,
    ]

    private static let autosaveName = "FreefallPanel"
    private static let margin: CGFloat = 16

    static func make(contentViewController: NSViewController) -> NSPanel {
        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 110),
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        panel.title = "Freefall FM"
        panel.contentViewController = contentViewController
        panel.isFloatingPanel = true
        panel.level = level
        panel.collectionBehavior = collectionBehavior
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        // `sharingType` is deliberately left at its default: the panel must be visible
        // to screen capture.
        panel.setContentSize(contentViewController.view.fittingSize)
        restorePosition(of: panel)
        return panel
    }

    /// Restores where the panel was last dragged, or puts it in the bottom-right corner.
    private static func restorePosition(of panel: NSPanel) {
        let restored = panel.setFrameUsingName(autosaveName)
        let onScreen = NSScreen.screens.contains { $0.visibleFrame.intersects(panel.frame) }
        if !restored || !onScreen {
            moveToDefaultPosition(panel)
        }
        panel.setFrameAutosaveName(autosaveName)
    }

    private static func moveToDefaultPosition(_ panel: NSPanel) {
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(
            x: visible.maxX - panel.frame.width - margin,
            y: visible.minY + margin
        ))
    }
}

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// NSPanel closes on Escape by default. The panel must stay visible.
    override func cancelOperation(_ sender: Any?) {}
}
