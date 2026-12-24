import SwiftUI

/// Pair's first step: what pairing does and what happens on the Mac
/// (PairStart).
struct PairStartView: View {
    let mac: NearbyMac
    let device: DeviceKind
    let onContinue: () -> Void
    let onCancel: () -> Void

    var body: some View {
        PairFirstStep(title: Text("Pair"), mac: mac, onContinue: onContinue, onCancel: onCancel) {
            Text("Pairing lets this \(device.rawValue) connect to \(mac.name). You only need to do it once.")
                .daylightFont(.body)
                .foregroundStyle(Color(.text))
        } ending: {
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
            if mac.kind == .sunshine {
                // Daylight 1.3.0 and older can't be told from Sunshine until
                // it's paired.
                Footnote(Text("If \(mac.name) is a Mac with Daylight, update Daylight on it first."), top: 12)
            }
        }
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
