import SwiftUI

/// Pair's PIN, which the Mac's owner enters on the Mac, until it expires
/// (PairPIN). Behind the alert when pairing fails, it stops counting down
/// at the failure (PairFailed).
struct PairPINView: View {
    let request: PairingRequest
    /// When pairing failed, if it did.
    let failedAt: Date?
    /// The name the Mac shows for this device, such as "Device 1A2B3C4D".
    let nameOnMacs: String
    let device: DeviceKind
    let onCancel: () -> Void

    var body: some View {
        let name = request.mac.name
        Page {
            NavigationRow(title: Text("Pair"), cancel: onCancel)
        } content: {
            VStack(spacing: 20) {
                Text("Enter this PIN on \(name)")
                    .daylightFont(.title)
                    .foregroundStyle(Color(.text))
                    .accessibilityAddTraits(.isHeader)
                PINDigits(pin: request.pin)
                    // The boxes stop growing before four no longer fit
                    // across the narrowest iPhone.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                Text("Expires in \(countdown)")
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.detail))
                Text("\(name) asks “Pair \(nameOnMacs)?”, its name for this \(device.rawValue). Enter the PIN there, then choose Pair & Allow.")
                    .daylightFont(.body)
                    .foregroundStyle(Color(.text))
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Waiting for \(name)…")
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.detail))
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.top, 48)
        } actions: {
            Text("If \(name) names a different device, choose Decline. If it doesn’t ask, check that Daylight is open on it with Host This Mac turned on, then try again.")
                .daylightFont(.footnote)
                .foregroundStyle(Color(.detail))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.bottom, 6)
        }
    }

    /// Minutes and seconds to go, counting down, or as they were when
    /// pairing failed.
    private var countdown: Text {
        let now = Date.now
        let start = min(failedAt ?? now, request.expires)
        return Text(timerInterval: start...request.expires, pauseTime: failedAt, countsDown: true, showsHours: false)
    }
}

/// The PIN's four digits, each in a box.
private struct PINDigits: View {
    let pin: PIN
    @ScaledMetric(relativeTo: .largeTitle) private var width: CGFloat = 60
    @ScaledMetric(relativeTo: .largeTitle) private var height: CGFloat = 76

    var body: some View {
        HStack(spacing: 12) {
            ForEach(pin.digits.indices, id: \.self) { index in
                Text(pin.digits[index], format: .number)
                    .daylightFont(.pin)
                    .monospacedDigit()
                    .foregroundStyle(Color(.text))
                    .frame(width: width, height: height)
                    .card(cornerRadius: 13)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("PIN \(pin.digits.map(String.init).joined(separator: " "))"))
    }
}

#Preview("Pair, PIN") { RootView(model: Scenario.pairPIN.makeModel(), navigation: Scenario.pairPIN.makeNavigation()) }
#Preview("Couldn't pair") { RootView(model: Scenario.pairFailed.makeModel(), navigation: Scenario.pairFailed.makeNavigation()) }
