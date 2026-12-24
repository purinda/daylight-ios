import SwiftUI

/// Pair's last step: the Mac is paired, with Connect Now and Done
/// (Paired).
struct PairedView: View {
    let mac: NearbyMac
    let device: DeviceKind
    /// Signed out, so signing in would add connections from anywhere.
    let suggestsSignIn: Bool
    let onConnect: () -> Void
    let onDone: () -> Void

    var body: some View {
        Page {
            MacArtwork(cornerRadius: 16)
                .frame(height: 200)
                .overlay(alignment: .bottomTrailing) {
                    PairedBadge()
                        // 18 points in from the picture's edge, less the
                        // badge's ring.
                        .padding(.trailing, 14)
                        .alignmentGuide(.bottom) { $0[VerticalAlignment.center] + 4 }
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
            VStack(alignment: .leading, spacing: 12) {
                Text("\(mac.name) is paired")
                    .daylightFont(.title)
                    .foregroundStyle(Color(.text))
                    .accessibilityAddTraits(.isHeader)
                Text("Connect whenever this \(device.rawValue) is on the same Wi‑Fi as \(mac.name).")
                    .daylightFont(.body)
                    .foregroundStyle(Color(.text))
                Group {
                    switch mac.kind {
                    case .mac:
                        Text("If \(mac.name) chose Pair Only, allow connections for this \(device.rawValue) in Paired Devices on the Mac first.")
                    case .sunshine:
                        Text("Clipboard & Files and connecting over the internet work only with Daylight on a Mac.")
                    }
                }
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
                if suggestsSignIn, mac.kind == .mac {
                    Text("To connect from anywhere, sign in with Apple in [Daylight Settings](daylight:settings).")
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.detail))
                        .tint(Color(.link))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 34)
        } actions: {
            VStack(spacing: 8) {
                Button("Connect Now", action: onConnect)
                    .buttonStyle(.pill(.large, padding: nil))
                    .accessibilityLabel(Text("Connect to \(mac.name)"))
                Button("Done", action: onDone)
                    .buttonStyle(.text(.body.weight(.medium)))
            }
            .padding(.horizontal, 16)
        }
    }
}

/// The check on the paired Mac's picture.
private struct PairedBadge: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(Color(.paper))
            .frame(width: 56, height: 56)
            .background(Circle().fill(Color(.positive)))
            // Sets the badge off the picture, in the page's colour.
            .padding(4)
            .background(Circle().fill(Color(.panel)))
            .accessibilityHidden(true)
    }
}

#Preview("Pair, done") { RootView(model: Scenario.pairDone.makeModel(), navigation: Scenario.pairDone.makeNavigation()) }
