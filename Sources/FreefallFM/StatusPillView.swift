import FreefallCore
import SwiftUI

/// Shown after the input has gone: speaking, how it ended, or why it failed.
struct StatusPillView: View {
    let queue: SpeechQueue
    let stop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                StatusLabel(status: queue.status)
                Spacer()
                switch queue.status.kind {
                case .speaking: button("Stop", action: stop)
                case .failed: button("Dismiss", action: queue.dismissFailure)
                default: EmptyView()
                }
            }
            .frame(height: 22)
            StatusDetail(status: queue.status)
        }
        .surfaceCard()
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(.white.opacity(0.14), in: .capsule)
                .overlay(Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 1))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}
