import AppKit
import SwiftUI

/// The field the text is typed into. AppKit rather than SwiftUI so that focus, Return
/// handling, the accessibility label and above all the exactness of the text are under
/// control: none of the system's typing corrections may rewrite what was typed.
final class SpeechField: NSTextField, NSTextFieldDelegate {
    static let label = "Freefall FM message"
    private static let maximumLines: CGFloat = 8

    var onSubmit: (String) -> Void = { _ in }
    var onCancel: () -> Void = {}

    init() {
        super.init(frame: .zero)
        placeholderString = "Say something, then press Return"
        font = .systemFont(ofSize: SurfaceStyle.bodySize)
        textColor = NSColor(SurfaceStyle.text)
        isBordered = false
        drawsBackground = false
        focusRingType = .none
        // Wraps, so a longer message can be checked before it is sent.
        usesSingleLineMode = false
        lineBreakMode = .byWordWrapping
        cell?.wraps = true
        cell?.isScrollable = false
        maximumNumberOfLines = 0
        isAutomaticTextCompletionEnabled = false
        delegate = self
        setAccessibilityLabel(Self.label)
        setAccessibilityIdentifier("speech-field")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Empties the field, including anything half-composed.
    func clear() {
        abortEditing()
        stringValue = ""
        invalidateIntrinsicContentSize()
    }

    /// As tall as the text, up to `maximumLines`; beyond that it scrolls.
    func height(forWidth width: CGFloat) -> CGFloat {
        guard let sizer = cell?.copy() as? NSTextFieldCell else { return 0 }
        func height(of text: String) -> CGFloat {
            sizer.stringValue = text
            return sizer.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude)).height
        }
        return min(height(of: currentEditor()?.string ?? stringValue), height(of: "") * Self.maximumLines)
    }

    func controlTextDidChange(_ notification: Notification) {
        invalidateIntrinsicContentSize()
    }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        if let editor = currentEditor() as? NSTextView {
            editor.isAutomaticQuoteSubstitutionEnabled = false
            editor.isAutomaticDashSubstitutionEnabled = false
            editor.isAutomaticTextReplacementEnabled = false
            editor.isAutomaticSpellingCorrectionEnabled = false
            editor.isContinuousSpellCheckingEnabled = false
            editor.smartInsertDeleteEnabled = false
            editor.inlinePredictionType = .no
            editor.writingToolsBehavior = .none
        }
        return true
    }

    /// The same, for the corrections that are only switched by user defaults.
    static func disableTypingCorrections() {
        for key in ["NSAutomaticPeriodSubstitutionEnabled", "NSAutomaticCapitalizationEnabled"] {
            UserDefaults.standard.set(false, forKey: key)
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        // Leave an input method's half-composed text alone.
        if textView.hasMarkedText() { return false }
        switch selector {
        case #selector(NSResponder.insertNewline(_:)),
             #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
            let text = textView.string
            clear()
            onSubmit(text)
        case #selector(NSResponder.cancelOperation(_:)):
            onCancel()
        default:
            return false
        }
        return true
    }
}

struct SpeechFieldView: NSViewRepresentable {
    let field: SpeechField

    func makeNSView(context: Context) -> SpeechField { field }
    func updateNSView(_ field: SpeechField, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SpeechField, context: Context) -> CGSize? {
        let width = proposal.width ?? SurfaceStyle.width
        return CGSize(width: width, height: nsView.height(forWidth: width))
    }
}
