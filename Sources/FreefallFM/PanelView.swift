import FreefallCore
import SwiftUI

struct PanelView: View {
    let queue: SpeechQueue

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SpeechField.label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            SpeechField { queue.submit($0) }
            Text(queue.lastLine.isEmpty ? " " : queue.lastLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityLabel("Last line spoken")
                .accessibilityValue(queue.lastLine)
            status
        }
        .padding(12)
        .frame(width: 360)
    }

    private var status: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 14)
            Text(statusText)
                .lineLimit(2)
                .help(statusText)
        }
        .font(.caption)
        // A fixed height, so the panel never moves when an error appears.
        .frame(height: 28, alignment: .top)
        .accessibilityElement(children: .ignore)
        // Without a role, the value is not exposed to anything reading the tree.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("Status")
        .accessibilityValue(statusText)
    }

    private var activity: String {
        guard queue.isSpeaking else { return "Idle" }
        return queue.queuedCount > 0 ? "Speaking, \(queue.queuedCount) queued" : "Speaking"
    }

    private var statusText: String {
        guard let failure = queue.failure else { return activity }
        let error = "Error: \(failure.message)"
        return queue.isSpeaking ? "\(activity). \(error)" : error
    }

    private var symbol: String {
        if queue.failure != nil { return "exclamationmark.triangle.fill" }
        return queue.isSpeaking ? "speaker.wave.2.fill" : "circle.fill"
    }

    private var tint: Color {
        if queue.failure != nil { return .orange }
        return queue.isSpeaking ? .accentColor : .secondary
    }
}
