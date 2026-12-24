import SwiftUI

/// Pair's first step when this device is paired with the Mac already, but
/// the computer that answers couldn't prove it's that Mac (section 4.9).
/// It blames neither the Mac nor the computer, since the app can't tell
/// which it is.
struct PairAgainView: View {
    let mac: NearbyMac
    let device: DeviceKind
    /// Whether the Mac is on the account too, whose connections use the
    /// pairing that this one would replace.
    let isOnAccount: Bool
    let onContinue: () -> Void
    let onCancel: () -> Void

    var body: some View {
        PairFirstStep(title: Text("Pair Again"), mac: mac, onContinue: onContinue, onCancel: onCancel) {
            VStack(alignment: .leading, spacing: 10) {
                Text("This computer says it’s \(mac.name), but it couldn’t be verified with this \(device.rawValue)’s pairing.")
                    .daylightFont(.body)
                    .foregroundStyle(Color(.text))
                Group {
                    switch mac.kind {
                    case .mac:
                        Text("That can happen if this \(device.rawValue) was removed from Paired Devices on \(mac.name), or if this is a different computer. Pair again only if you know it’s \(mac.name).")
                    case .sunshine:
                        Text("That can happen if this \(device.rawValue) was removed in Sunshine on \(mac.name), or if this is a different computer. Pair again only if you know it’s \(mac.name).")
                    }
                }
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
            }
        } ending: {
            Footnote(Text("This \(device.rawValue) keeps its current pairing until the new one is finished."), top: 12)
            if isOnAccount {
                Footnote(Text("If this turns out to be a different computer, you’ll need to pair with \(mac.name) again to connect to it on your account."),
                         top: 8)
            }
        }
    }
}

#Preview("Pair Again") { RootView(model: Scenario.pairAgain.makeModel(), navigation: Scenario.pairAgain.makeNavigation()) }
#Preview("Pair Again, on the account") { RootView(model: Scenario.pairAgainOnAccount.makeModel(), navigation: Scenario.pairAgainOnAccount.makeNavigation()) }
