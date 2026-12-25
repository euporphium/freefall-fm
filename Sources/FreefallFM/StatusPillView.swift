import FreefallCore
import SwiftUI

/// Shown after the input has gone: speaking, how it ended, or why it failed.
struct StatusPillView: View {
    let queue: SpeechQueue
    let stop: () -> Void

    var body: some View {
        // The button is centered on the card, so it stays put when the text changes.
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                StatusLabel(status: queue.status)
                    .font(.system(size: SurfaceStyle.headingSize, weight: .semibold))
                StatusDetail(status: queue.status)
                    .font(.system(size: 13))
                    // An error is worth a third line: the reason must not be cut off.
                    .lineLimit(queue.status.kind == .failed ? 3 : 2)
            }
            switch queue.status.kind {
            case .speaking: Button("Stop", action: stop)
            case .failed: Button("Dismiss", action: queue.dismissFailure)
            default: EmptyView()
            }
        }
        .buttonStyle(CardButtonStyle())
        .surfaceCard()
    }
}

private struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(.white.opacity(configuration.isPressed ? 0.24 : 0.13), in: .capsule)
            .contentShape(.capsule)
            .fixedSize()
    }
}
