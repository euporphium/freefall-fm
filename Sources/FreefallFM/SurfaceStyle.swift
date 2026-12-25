import FreefallCore
import SwiftUI

/// Colors for the temporary surfaces. They sit on top of anything, so the background is
/// opaque and every color is fixed: contrast never depends on what is behind.
enum SurfaceStyle {
    static let width: CGFloat = 420
    static let background = Color(white: 0.11)
    static let text = Color.white
    static let secondaryText = Color(white: 0.78)

    static func tint(_ kind: SpeechStatus.Kind) -> Color {
        switch kind {
        case .failed: Color(red: 1, green: 0.72, blue: 0.28)
        case .speaking: Color(red: 0.47, green: 0.75, blue: 1)
        case .spoken: Color(red: 0.45, green: 0.87, blue: 0.53)
        case .ready, .stopped: secondaryText
        }
    }

    static func symbol(_ kind: SpeechStatus.Kind) -> String {
        switch kind {
        case .failed: "exclamationmark.triangle.fill"
        case .speaking: "speaker.wave.2.fill"
        case .spoken: "checkmark.circle.fill"
        case .stopped: "stop.circle.fill"
        case .ready: "circle.fill"
        }
    }
}

extension View {
    /// The card both surfaces are drawn on. The light rim separates it from dark
    /// backgrounds, the window shadow from light ones.
    func surfaceCard() -> some View {
        padding(12)
            .frame(width: SurfaceStyle.width)
            .background(SurfaceStyle.background, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.4), lineWidth: 1))
            .foregroundStyle(SurfaceStyle.text)
    }
}

/// Icon and words together, so the state never rests on color alone.
struct StatusLabel: View {
    let status: SpeechStatus

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: SurfaceStyle.symbol(status.kind))
                .frame(width: 16)
            Text(status.title)
                .lineLimit(1)
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(SurfaceStyle.tint(status.kind))
        .accessibilityElement(children: .ignore)
        // Without a role, the value is not exposed to anything reading the tree.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("Status")
        .accessibilityValue(status.title)
    }
}

/// The line concerned, or the reason it failed. Two lines, always reserved, so nothing
/// moves when the state changes.
struct StatusDetail: View {
    let status: SpeechStatus

    var body: some View {
        Text(status.detail)
            .font(.system(size: 12))
            .foregroundStyle(SurfaceStyle.secondaryText)
            .lineLimit(2, reservesSpace: true)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(status.detail)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityLabel("Status detail")
            .accessibilityValue(status.detail)
    }
}
