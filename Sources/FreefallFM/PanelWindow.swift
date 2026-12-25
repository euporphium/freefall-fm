import AppKit
import SwiftUI

/// Everything about how the two temporary surfaces behave as *windows* lives in this
/// file, so it is cheap to change after testing against a particular input source.
///
/// Both are borderless, *non-activating* panels. The input becomes the key window, so
/// keystrokes land in it, while the app you were in stays active and gets the keyboard
/// back the moment the panel closes. The status pill never takes the keyboard at all.
/// An input source that posts keystrokes to the *active app* rather than to the system
/// would need `.nonactivatingPanel` removed, and the previous app re-activated on close.
@MainActor
enum PanelWindow {
    static let styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
    static let level: NSWindow.Level = .floating
    static let collectionBehavior: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle,
    ]
    private static let margin: CGFloat = 16

    static func make(title: String, takesKeyboard: Bool, content: some View) -> NSPanel {
        let panel = OverlayPanel(contentRect: .zero, styleMask: styleMask, backing: .buffered, defer: false)
        panel.takesKeyboard = takesKeyboard
        panel.title = title  // Not drawn; names the window for accessibility.
        panel.contentView = FirstMouseHostingView(rootView: content)
        panel.setContentSize(panel.contentView!.fittingSize)
        panel.isFloatingPanel = true
        panel.level = level
        panel.collectionBehavior = collectionBehavior
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)
        // Hiding the app, to hand activation back, must not take the status with it.
        panel.canHide = false
        // `sharingType` is deliberately left at its default: both must be visible to
        // screen capture.
        return panel
    }

    /// Bottom-right corner of the screen being worked on. A fixed place, so that anything
    /// watching by screenshot knows where to look. The surfaces grow up from it.
    static func place(_ panel: NSPanel) {
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        // The content may have changed size while it was hidden.
        panel.layoutIfNeeded()
        panel.setFrameOrigin(NSPoint(
            x: visible.maxX - panel.frame.width - margin,
            y: visible.minY + margin
        ))
    }
}

private final class OverlayPanel: NSPanel {
    var takesKeyboard = false
    override var canBecomeKey: Bool { takesKeyboard }
    override var canBecomeMain: Bool { false }

    /// The content decides the size. Grow up and to the left, so the corner stays put.
    override func setFrame(_ frame: NSRect, display: Bool) {
        var frame = frame
        if frame.size != self.frame.size {
            frame.origin = NSPoint(x: self.frame.maxX - frame.width, y: self.frame.minY)
        }
        super.setFrame(frame, display: display)
        // The shadow is drawn from the content's shape, which has changed with it.
        invalidateShadow()
    }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    /// One click on a button or the field is enough, even from another app.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
