import FreefallCore
import SwiftUI

/// The look of the two temporary surfaces. They sit on top of anything, so the background
/// is opaque and every color is fixed: contrast never depends on what is behind.
///
/// There is one color, and it means something went wrong. Everything else is quiet.
enum SurfaceStyle {
    static let width: CGFloat = 400
    /// Room for a heading and two lines. Shorter content is centered in it, so the input
    /// and the status card that takes its place are the same size.
    static let minHeight: CGFloat = 74
    static let inset: CGFloat = 18
    static let background = Color(white: 0.15)
    static let text = Color(white: 0.96)
    static let secondaryText = Color(white: 0.72)
    static let warning = Color(red: 1, green: 0.72, blue: 0.28)

    static let headingSize: CGFloat = 13
    static let bodySize: CGFloat = 14

    static func symbol(_ kind: SpeechStatus.Kind) -> String? {
        switch kind {
        case .failed: "exclamationmark.triangle.fill"
        case .speaking: "speaker.wave.2.fill"
        case .spoken: "checkmark"
        case .stopped: "stop.fill"
        case .ready: nil
        }
    }
}

extension View {
    /// The card both surfaces are drawn on. The rim separates it from dark backgrounds,
    /// the window shadow from light ones.
    func surfaceCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return padding(.horizontal, SurfaceStyle.inset)
            .padding(.vertical, 11)
            .frame(width: SurfaceStyle.width)
            .frame(minHeight: SurfaceStyle.minHeight)
            .background(SurfaceStyle.background, in: shape)
            .overlay(shape.strokeBorder(
                .linearGradient(colors: [.white.opacity(0.28), .white.opacity(0.14)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1))
            .foregroundStyle(SurfaceStyle.text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The state in words, with a shape to know it by at a glance.
struct StatusLabel: View {
    let status: SpeechStatus
    var color = SurfaceStyle.text

    var body: some View {
        HStack(spacing: 5) {
            if let symbol = SurfaceStyle.symbol(status.kind) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    // One width for every symbol, so the words start in the same place.
                    .frame(width: 15, alignment: .leading)
            }
            Text(status.title).lineLimit(1)
        }
        .foregroundStyle(status.kind == .failed ? SurfaceStyle.warning : color)
        .accessibilityElement(children: .ignore)
        // Without a role, the value is not exposed to anything reading the tree.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("Status")
        .accessibilityValue(status.title)
    }
}

/// The line concerned, or the reason it failed.
struct StatusDetail: View {
    let status: SpeechStatus

    var body: some View {
        Text(status.detail)
            .foregroundStyle(SurfaceStyle.secondaryText)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(status.detail)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityLabel("Status detail")
            .accessibilityValue(status.detail)
    }
}
