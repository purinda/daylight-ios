import SwiftUI

/// Connecting to a Mac, with Cancel (Connecting).
struct ConnectingView: View {
    let mac: MacSummary
    let onCancel: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 0) {
                MacArtwork()
                    .frame(height: 190)
                VStack(alignment: .leading, spacing: 4) {
                    Text(mac.name)
                        .daylightFont(.title)
                        .foregroundStyle(Color(.text))
                    if let hostName = mac.hostName {
                        Text(hostName)
                            .daylightFont(.subheadline)
                            .foregroundStyle(Color(.detail))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 16, leading: 18, bottom: 18, trailing: 18))
                .accessibilityElement(children: .combine)
            }
            .card(extraShadow: true)
            .padding(.horizontal, 24)
            // Lower on the screen, as the board has it, where there's room.
            .padding(.top, verticalSizeClass == .compact ? 16 : 110)
            HStack(spacing: 10) {
                ProgressView()
                Text("Connecting…")
                    .daylightFont(.body)
                    .foregroundStyle(Color(.detail))
            }
            .frame(minHeight: 44)
            .padding(.top, 28)
            .accessibilityElement(children: .combine)
        } actions: {
            Button("Cancel", action: onCancel)
                .buttonStyle(.pill(.large, .secondary, padding: nil))
                .padding(.horizontal, 16)
        }
    }
}

#Preview("Connecting") { RootView(model: Scenario.connecting.makeModel(), navigation: Scenario.connecting.makeNavigation()) }
#Preview("Couldn't connect") { RootView(model: Scenario.connectError.makeModel(), navigation: Scenario.connectError.makeNavigation()) }
#Preview("No answer") { RootView(model: Scenario.connectNoAnswer.makeModel(), navigation: Scenario.connectNoAnswer.makeNavigation()) }
