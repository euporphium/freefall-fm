import FreefallCore
import SwiftUI

/// The summoned input: what it is, what the app is doing, and somewhere to type. The card
/// itself is the field; it grows with the text.
struct InputView: View {
    let queue: SpeechQueue
    let field: SpeechField

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Freefall FM")
                Spacer()
                StatusLabel(status: queue.status, color: SurfaceStyle.secondaryText)
            }
            .font(.system(size: SurfaceStyle.headingSize, weight: .medium))
            .foregroundStyle(SurfaceStyle.secondaryText)

            SpeechFieldView(field: field)
                // The text editor draws a little outside the field: room the caret needs at
                // the sides, but above it would show the feet of a line scrolled away.
                .mask { Rectangle().padding(.horizontal, -4) }

            if !queue.status.detail.isEmpty {
                Rectangle()
                    .fill(.white.opacity(0.1))
                    .frame(height: 1)
                    .padding(.top, 5)
                    .padding(.bottom, 3)
                StatusDetail(status: queue.status)
                    .font(.system(size: 12))
                    .lineLimit(2)
            }
        }
        .surfaceCard()
    }
}
