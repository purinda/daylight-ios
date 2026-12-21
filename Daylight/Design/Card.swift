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

/// A section's heading on Macs, such as "On this network".
struct SectionHeader: View {
    let title: LocalizedStringKey
    var isFirst = false

    var body: some View {
        Text(title)
            .daylightFont(.footnote.weight(.semibold))
            .foregroundStyle(Color(.detail))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, isFirst ? 22 : 26)
            .padding(.bottom, 8)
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

/// The Alpine Dawn artwork that stands for a Mac, as in the Mac app (D5).
struct MacArtwork: View {
    var cornerRadius: CGFloat = 0
    /// Grey and faded, for a Mac that can't connect now.
    var dimmed = false

    var body: some View {
        Color.clear
            .overlay {
                Image(.alpineDawn)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .grayscale(dimmed ? 1 : 0)
            .opacity(dimmed ? 0.55 : 1)
            .accessibilityHidden(true)
    }
}
