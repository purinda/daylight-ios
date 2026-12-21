import SwiftUI

/// Welcome, on the first launch (section 4.1). Continue goes on to Macs,
/// where iOS asks for Local Network access (A14). There is no sign-in step.
struct WelcomeView: View {
    let device: DeviceKind
    let onContinue: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    MacArtwork()
                        .frame(height: 280)
                    Image(.daylightIcon)
                        .resizable()
                        .frame(width: 84, height: 84)
                        .shadow(color: Color(red: 16 / 255, green: 25 / 255, blue: 39 / 255).opacity(0.3), radius: 7, y: 6)
                        .padding(.top, -46)
                        .accessibilityHidden(true)
                    VStack(spacing: 6) {
                        Text("Daylight")
                            .daylightFont(.largeTitle)
                            .foregroundStyle(Color(.text))
                            .accessibilityAddTraits(.isHeader)
                        Text("Your Mac’s desktop, on your \(device.rawValue).")
                            .daylightFont(.body)
                            .foregroundStyle(Color(.detail))
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .padding(.top, 10)
                    VStack(alignment: .leading, spacing: 18) {
                        Point(symbol: "wifi", title: "Find Macs nearby",
                              text: "Macs on the same Wi‑Fi appear on their own. No account needed.")
                        Point(symbol: "lock", title: "Pair once",
                              text: "Enter a PIN on your Mac, and this \(device.rawValue) is trusted from then on.")
                        Point(symbol: "globe", title: "Connect from anywhere",
                              text: "Optional: sign in with Apple in Daylight Settings to use your Macs over the internet.")
                    }
                    .frame(maxWidth: Layout.readableWidth, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.top, 26)
                    Spacer(minLength: 24)
                    VStack(spacing: 12) {
                        Button("Continue", action: onContinue)
                            .buttonStyle(.pill(.large, padding: nil))
                        Text("Your Mac needs Daylight with Host This Mac turned on.")
                            .daylightFont(.footnote)
                            .foregroundStyle(Color(.detail))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: Layout.readableWidth)
                    .padding(.horizontal, 24)
                    .padding(.bottom, proxy.safeAreaInsets.bottom > 0 ? 0 : 16)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height + proxy.safeAreaInsets.top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .ignoresSafeArea(.container, edges: .top)
        }
        .background(Color(.panel))
    }

    /// One of the three things Welcome explains.
    private struct Point: View {
        let symbol: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey

        var body: some View {
            HStack(alignment: .top, spacing: 14) {
                SymbolIcon(symbol, size: 22, box: 28)
                    .foregroundStyle(Color(.link))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .daylightFont(.headline)
                        .foregroundStyle(Color(.text))
                    Text(text)
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.detail))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview("Welcome") {
    WelcomeView(device: .iPhone) {}
}

#Preview("Welcome, iPad") {
    WelcomeView(device: .iPad) {}
}
