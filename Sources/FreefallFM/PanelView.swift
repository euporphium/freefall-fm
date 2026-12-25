import SwiftUI

struct PanelView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SpeechField.label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            SpeechField { model.submit($0) }
            Text(model.lastLine.isEmpty ? " " : model.lastLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityLabel("Last line spoken")
                .accessibilityValue(model.lastLine)
        }
        .padding(12)
        .frame(width: 360)
    }
}
