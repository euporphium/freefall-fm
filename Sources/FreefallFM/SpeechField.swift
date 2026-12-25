import AppKit
import SwiftUI

/// The single-line field the agent types into. AppKit rather than SwiftUI so that focus,
/// Return handling and the accessibility label are exact.
struct SpeechField: NSViewRepresentable {
    static let label = "Freefall FM: type here and press Return to speak"

    let onSubmit: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSubmit: onSubmit)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = FirstMouseTextField()
        field.placeholderString = "Type here and press Return to speak"
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = context.coordinator
        field.setAccessibilityLabel(Self.label)
        field.setAccessibilityIdentifier("speech-field")
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.onSubmit = onSubmit
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextField, context: Context) -> CGSize? {
        // Keep a long message from widening the panel.
        CGSize(width: proposal.width ?? 320, height: nsView.intrinsicContentSize.height)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var onSubmit: (String) -> Void

        init(onSubmit: @escaping (String) -> Void) {
            self.onSubmit = onSubmit
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:))
                || selector == #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:))
            else { return false }
            // Leave an input method's half-composed text alone.
            if textView.hasMarkedText() { return false }
            let text = textView.string
            // Clearing in place (rather than ending editing) keeps focus in the field.
            textView.string = ""
            control.stringValue = ""
            onSubmit(text)
            return true
        }
    }
}

private final class FirstMouseTextField: NSTextField {
    /// The click that activates the app should also land in the field.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.initialFirstResponder = self
    }
}
