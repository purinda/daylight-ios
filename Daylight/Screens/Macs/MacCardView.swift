import SwiftUI

/// A Mac on Macs: a large card with the Mac's artwork across the top, or a
/// row with a small picture. Pair, Connect or Pair Again, when the Mac can
/// do any of them.
struct MacCardView: View {
    let card: MacCard
    let isLarge: Bool
    var lastScreen: UIImage?
    let pair: () -> Void
    let connect: () -> Void
    let pairAgain: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var dotSize: CGFloat = 8

    var body: some View {
        if isLarge {
            VStack(spacing: 0) {
                MacArtwork(lastScreen: lastScreen, showsBadge: true)
                    .frame(height: 150)
                details(nameFont: .cardTitle, statusSpacing: 3, connectPadding: 22)
                    .padding(EdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16))
            }
            .card()
        } else {
            HStack(spacing: 12) {
                MacArtwork(cornerRadius: 12, dimmed: !canConnect, lastScreen: lastScreen)
                    .frame(width: 56, height: 56)
                details(nameFont: .headline, statusSpacing: 2, connectPadding: 18)
            }
            .padding(12)
            .card()
        }
    }

    private var canConnect: Bool { card.status == .online }

    /// The name and status, then the button beside them, or under them at
    /// accessibility text sizes.
    private func details(nameFont: DaylightFont, statusSpacing: CGFloat, connectPadding: CGFloat) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: statusSpacing) {
                Text(card.name)
                    .daylightFont(nameFont)
                    .foregroundStyle(Color(.text))
                status
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            action(connectPadding: connectPadding)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch card.status {
        case .notPaired(let hostName):
            Text("\(hostName) · Not paired")
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
        case .online:
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(.positive))
                    .frame(width: dotSize, height: dotSize)
                    .accessibilityHidden(true)
                Text("Online")
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.positive))
            }
        case .notOnline:
            Text("Not online")
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
        case .notOnThisNetwork:
            Text("Not on this network")
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
        case .notVerified:
            Text("Not verified")
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
        }
    }

    @ViewBuilder
    private func action(connectPadding: CGFloat) -> some View {
        switch card.status {
        case .notPaired:
            Button("Pair", action: pair)
                .buttonStyle(.pill(padding: 24))
                .fixedSize()
                .accessibilityLabel(Text("Pair with \(card.name)"))
        case .online:
            Button("Connect", action: connect)
                .buttonStyle(.pill(padding: connectPadding))
                .fixedSize()
                .accessibilityLabel(Text("Connect to \(card.name)"))
        case .notVerified(let isOnlineOnAccount):
            Button("Pair Again", action: pairAgain)
                .buttonStyle(.pill(.regular, isOnlineOnAccount ? .secondary : .prominent, padding: 18))
                .fixedSize()
                .accessibilityLabel(Text("Pair again with \(card.name)"))
        case .notOnline, .notOnThisNetwork:
            EmptyView()
        }
    }
}

#Preview("Cards") {
    ScrollView {
        VStack(spacing: 12) {
            MacCardView(card: .init(id: SampleMacs.studioID, name: "Studio Mac", status: .notPaired(hostName: "studio.local")),
                        isLarge: true, pair: {}, connect: {}, pairAgain: {})
            MacCardView(card: .init(id: SampleMacs.studioID, name: "Studio Mac", status: .online),
                        isLarge: true, pair: {}, connect: {}, pairAgain: {})
            MacCardView(card: .init(id: SampleMacs.airID, name: "MacBook Air", status: .online),
                        isLarge: false, pair: {}, connect: {}, pairAgain: {})
            MacCardView(card: .init(id: SampleMacs.airID, name: "MacBook Air", status: .notOnline),
                        isLarge: false, pair: {}, connect: {}, pairAgain: {})
            MacCardView(card: .init(id: SampleMacs.airID, name: "MacBook Air", status: .notOnThisNetwork),
                        isLarge: false, pair: {}, connect: {}, pairAgain: {})
            MacCardView(card: .init(id: SampleMacs.studioID, name: "Studio Mac",
                                    status: .notVerified(isOnlineOnAccount: false)),
                        isLarge: false, pair: {}, connect: {}, pairAgain: {})
            MacCardView(card: .init(id: SampleMacs.studioID, name: "Studio Mac",
                                    status: .notVerified(isOnlineOnAccount: true)),
                        isLarge: false, pair: {}, connect: {}, pairAgain: {})
        }
        .padding(16)
    }
    .background(Color(.panel))
}
