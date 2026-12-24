import SwiftUI

/// Pair's first step: the Mac, what pairing with it means, what happens on
/// the Mac, or in Sunshine, and Continue. `PairStartView` and `PairAgainView` say what is
/// different about pairing for the first time and pairing again.
struct PairFirstStep<Meaning: View, Ending: View>: View {
    let title: Text
    let mac: NearbyMac
    let onContinue: () -> Void
    let onCancel: () -> Void
    /// What pairing means, above the steps.
    @ViewBuilder let meaning: Meaning
    /// What to know before continuing, under the steps.
    @ViewBuilder let ending: Ending

    var body: some View {
        Page {
            NavigationRow(title: title, cancel: onCancel)
        } content: {
            macCard
                .padding(.horizontal, 16)
                .padding(.top, 16)
            meaning
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
            NumberedSteps(steps)
                .padding(.horizontal, 16)
                .padding(.top, 18)
            ending
        } actions: {
            VStack(spacing: 10) {
                Button("Continue", action: onContinue)
                    .buttonStyle(.pill(.large, padding: nil))
                TrustedNetworkNote()
            }
            .padding(.horizontal, 16)
        }
    }

    private var steps: [Text] {
        switch mac.kind {
        case .mac:
            [Text("Keep Daylight open on \(mac.name) with Host This Mac turned on."),
             Text("Choose Continue to get a PIN."),
             Text("Enter the PIN on \(mac.name), then choose Pair & Allow.")]
        case .sunshine:
            [Text("On \(mac.name) or another computer on this network, open Sunshine’s web page and sign in:\n\(Text(verbatim: mac.sunshinePage).fontWeight(.semibold))"),
             Text("Choose Continue to get a PIN."),
             Text("In Sunshine, choose PIN and enter it there.")]
        }
    }

    private var macCard: some View {
        HStack(spacing: 14) {
            MacArtwork(cornerRadius: 12)
                .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 2) {
                Text(mac.name)
                    .daylightFont(.cardTitle)
                    .foregroundStyle(Color(.text))
                Text(mac.hostName)
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.detail))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
        .padding(12)
        .card()
    }
}
