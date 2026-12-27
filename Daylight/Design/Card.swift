import SwiftUI

extension View {
    /// The canvas's card: paper, with rounded corners that clip what it
    /// holds, a hairline ring and a soft shadow.
    func card(cornerRadius: CGFloat = 16, extraShadow: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return clipShape(shape)
            .background {
                shape
                    .fill(Color(.paper))
                    .shadow(color: Color(red: 39 / 255, green: 52 / 255, blue: 69 / 255).opacity(0.08), radius: 6, y: 4)
                    .shadow(color: extraShadow ? Color(red: 16 / 255, green: 25 / 255, blue: 39 / 255).opacity(0.16) : .clear,
                            radius: 16, y: 12)
            }
            .overlay {
                // A 0.6-point ring just outside the card's edge.
                RoundedRectangle(cornerRadius: cornerRadius + 0.3, style: .continuous)
                    .stroke(Color(red: 21 / 255, green: 25 / 255, blue: 32 / 255).opacity(0.2), lineWidth: 0.6)
                    .padding(-0.3)
                    .allowsHitTesting(false)
            }
    }
}

/// A section's heading, such as "On this network" on Macs or "Paired
/// Macs" in Settings.
struct SectionHeader: View {
    let title: LocalizedStringKey
    let top: CGFloat
    let bottom: CGFloat
    /// The space at each side, which puts the heading 4 points inside the
    /// cards under it.
    let inset: CGFloat

    /// A heading on Macs, spaced as its boards space them.
    init(title: LocalizedStringKey, isFirst: Bool = false) {
        self.init(title: title, top: isFirst ? 22 : 26, bottom: 8)
    }

    /// A heading with its own space above and below, as in Settings, and
    /// inset as its cards are.
    init(title: LocalizedStringKey, top: CGFloat, bottom: CGFloat, inset: CGFloat = 20) {
        self.title = title
        self.top = top
        self.bottom = bottom
        self.inset = inset
    }

    var body: some View {
        Text(title)
            .daylightFont(.footnote.weight(.semibold))
            .foregroundStyle(Color(.detail))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, inset)
            .padding(.top, top)
            .padding(.bottom, bottom)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A line of small print under a section or a card.
struct Footnote: View {
    let text: Text
    var top: CGFloat = 10

    init(_ text: Text, top: CGFloat = 10) {
        self.text = text
        self.top = top
    }

    var body: some View {
        text
            .daylightFont(.footnote)
            .foregroundStyle(Color(.detail))
            .tint(Color(.link))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, top)
    }
}

/// Show Alpine Dawn whenever there is no trusted local thumbnail to show.
struct MacArtwork: View {
    var cornerRadius: CGFloat = 0
    /// Grey and faded, for a Mac that can't connect now.
    var dimmed = false
    var lastScreen: UIImage?
    var showsBadge = false
    @Environment(\.scenePhase) private var phase

    // Avoid including a private desktop in the app switcher.
    private var thumbnail: UIImage? { phase == .active ? lastScreen : nil }

    var body: some View {
        Color.clear
            .overlay {
                // Clipping hides what doesn't fit of the picture, but it
                // would still take the touches there, over the buttons of
                // the card above.
                (thumbnail.map { Image(uiImage: $0) } ?? Image(.alpineDawn))
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .contentShape(Rectangle())
            .grayscale(dimmed ? 1 : 0)
            .opacity(dimmed ? 0.55 : 1)
            .accessibilityHidden(true)
            .overlay(alignment: .bottomLeading) {
                if showsBadge, thumbnail != nil {
                    HStack(spacing: 5) {
                        Image(systemName: "clock").accessibilityHidden(true)
                        Text("Last session")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.75), in: Capsule())
                    .padding(.leading, 11)
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
                }
            }
    }
}
