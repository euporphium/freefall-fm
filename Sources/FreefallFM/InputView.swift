import FreefallCore
import SwiftUI

/// The summoned input: what it is, what the app is doing, and somewhere to type.
struct InputView: View {
    let queue: SpeechQueue
    let field: SpeechField

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Freefall FM")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                StatusLabel(status: queue.status)
            }
            SpeechFieldView(field: field)
                .frame(height: 54)
                .padding(6)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.55), lineWidth: 1))
            StatusDetail(status: queue.status)
        }
        .surfaceCard()
    }
}
