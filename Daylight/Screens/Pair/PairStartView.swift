import SwiftUI

/// Pair's first step: what pairing does and what happens on the Mac
/// (PairStart).
struct PairStartView: View {
    let mac: NearbyMac
    let device: DeviceKind
    let onContinue: () -> Void
    let onCancel: () -> Void

    var body: some View {
        Page {
            NavigationRow(title: Text("Pair"), cancel: onCancel)
        } content: {
            macCard
                .padding(.horizontal, 16)
                .padding(.top, 16)
            Text("Pairing lets this \(device.rawValue) connect to \(mac.name). You only need to do it once.")
                .daylightFont(.body)
                .foregroundStyle(Color(.text))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
            NumberedSteps([
                Text("Keep Daylight open on \(mac.name) with Host This Mac turned on."),
                Text("Choose Continue to get a PIN."),
                Text("Enter the PIN on \(mac.name), then choose Pair & Allow."),
            ])
            .padding(.horizontal, 16)
            .padding(.top, 18)
            HStack(spacing: 8) {
                SymbolIcon("checkmark.circle", size: 18, box: 20, relativeTo: .subheadline)
                Text("Found \(mac.name) on this network.")
                    .daylightFont(.subheadline)
            }
            .foregroundStyle(Color(.positive))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .accessibilityElement(children: .combine)
        } actions: {
            VStack(spacing: 10) {
                Button("Continue", action: onContinue)
                    .buttonStyle(.pill(.large, padding: nil))
                TrustedNetworkNote()
            }
            .padding(.horizontal, 16)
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

/// Steps in a card, each with its number in a circle.
struct NumberedSteps: View {
    let steps: [Text]
    @ScaledMetric(relativeTo: .subheadline) private var circle: CGFloat = 24

    init(_ steps: [Text]) {
        self.steps = steps
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(steps.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle()
                        .fill(Color(.line))
                        .frame(height: 1)
                }
                HStack(alignment: .top, spacing: 12) {
                    Text(index + 1, format: .number)
                        .daylightFont(.stepNumber)
                        .foregroundStyle(.white)
                        .frame(width: circle, height: circle)
                        .background(Circle().fill(Color(.button)))
                    steps[index]
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.text))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .card(cornerRadius: 13)
    }
}

/// "Pair on a network you trust", under Pair's main button.
struct TrustedNetworkNote: View {
    var body: some View {
        Text("Pair on a network you trust, such as your home Wi‑Fi.")
            .daylightFont(.footnote)
            .foregroundStyle(Color(.detail))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
    }
}

#Preview("Pair, start") { RootView(model: Scenario.pairStart.makeModel(), navigation: Scenario.pairStart.makeNavigation()) }
