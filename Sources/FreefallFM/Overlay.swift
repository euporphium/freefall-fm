import AppKit
import FreefallCore
import Observation
import SwiftUI

/// Decides what is on screen. Normally nothing; the input while it has been summoned;
/// otherwise the status pill while there is something to report.
@MainActor
final class Overlay: NSObject, NSWindowDelegate {
    /// Called whenever the status changes, for the menu bar item.
    var onStatusChange: (SpeechStatus) -> Void = { _ in } {
        didSet { onStatusChange(queue.status) }
    }

    /// How long "Spoken" or "Stopped" stays up.
    private static let linger: Duration = .seconds(5)

    private let queue: SpeechQueue
    private let field = SpeechField()
    private let input: NSPanel
    private let pill: NSPanel
    private var previousKind: SpeechStatus.Kind
    private var hidePill: Task<Void, Never>?

    init(queue: SpeechQueue, stop: @escaping () -> Void) {
        self.queue = queue
        previousKind = queue.status.kind
        input = PanelWindow.make(
            title: "Freefall FM", takesKeyboard: true, content: InputView(queue: queue, field: field))
        pill = PanelWindow.make(
            title: "Freefall FM status", takesKeyboard: false, content: StatusPillView(queue: queue, stop: stop))
        super.init()
        input.delegate = self
        field.onSubmit = { [weak self] text in
            queue.submit(text)
            self?.dismiss()
        }
        field.onCancel = { [weak self] in self?.dismiss() }
        observe()
    }

    var isInputShown: Bool { input.isVisible }

    /// Shows the input, empty and focused. Safe to repeat: it never hides, so whoever
    /// presses the shortcut need not know whether the input is already open, and what
    /// they type next is the whole message.
    func summon() {
        removePill()
        field.clear()
        if !input.isVisible { PanelWindow.place(input) }
        input.makeKeyAndOrderFront(nil)
        input.orderFrontRegardless()
        input.contentView?.layoutSubtreeIfNeeded()
        input.makeFirstResponder(field)
    }

    func dismiss() {
        guard input.isVisible else { return }
        field.clear()
        input.orderOut(nil)
        // Opening the app from Finder or Spotlight activates it. Give that back, unless
        // another of our windows is in use.
        // (Summoned by the shortcut, another app is still frontmost and needs nothing.)
        let isFrontmost = NSWorkspace.shared.frontmostApplication == .current
        if isFrontmost, !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }) {
            NSApp.hide(nil)
        }
        if queue.status.kind == .speaking || queue.status.kind == .failed { showPill() }
    }

    /// The input is temporary: clicking elsewhere puts it away.
    func windowDidResignKey(_ notification: Notification) {
        dismiss()
    }

    private func observe() {
        withObservationTracking {
            _ = queue.status
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.statusChanged()
                self?.observe()
            }
        }
    }

    private func statusChanged() {
        let status = queue.status
        onStatusChange(status)
        let wasSpeaking = previousKind == .speaking
        previousKind = status.kind
        // The input shows the status itself.
        guard !input.isVisible else { return }

        switch status.kind {
        case .speaking, .failed:
            showPill()
        case .spoken, .stopped:
            guard wasSpeaking || pill.isVisible else { return }
            showPill()
            hidePill = Task { [weak self] in
                try? await Task.sleep(for: Self.linger)
                guard !Task.isCancelled else { return }
                await self?.fadePill()
            }
        case .ready:
            removePill()
        }
    }

    private func showPill() {
        hidePill?.cancel()
        // Takes over from a fade that is under way.
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0
            pill.animator().alphaValue = 1
        }
        if !pill.isVisible { PanelWindow.place(pill) }
        pill.orderFrontRegardless()
    }

    private func removePill() {
        hidePill?.cancel()
        pill.orderOut(nil)
    }

    /// Leaving by itself, the card should not catch the eye.
    private func fadePill() async {
        await NSAnimationContext.runAnimationGroup {
            $0.duration = 0.4
            pill.animator().alphaValue = 0
        }
        guard !Task.isCancelled else { return }
        pill.orderOut(nil)
    }
}
