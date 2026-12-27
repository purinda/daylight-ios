import SwiftUI

/// Continue is the only action that completes Welcome and starts discovery.
/// Sharing the download link or reading either set of instructions can be
/// done before granting Local Network access.
struct WelcomeView: View {
    let device: DeviceKind
    @Binding var showsSunshineSetup: Bool
    let onContinue: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let wide = device == .iPad && proxy.size.width >= Layout.readableWidth + 32
            ScrollView {
                VStack(spacing: 0) {
                    banner(wide: wide)
                    Text("Set up Daylight")
                        .daylightFont(wide ? .largeTitle : Self.heading)
                        .foregroundStyle(Color(.text))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 22)
                        .padding(.top, wide ? 8 : 0)
                    SetupInstructions(device: device, showsSunshineSetup: $showsSunshineSetup,
                                      wide: wide, onContinue: onContinue)
                        .padding(.top, wide ? 16 : 9)
                        .padding(.bottom, max(0, (wide ? 37 : 29) - proxy.safeAreaInsets.bottom))
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height + proxy.safeAreaInsets.top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .ignoresSafeArea(.container, edges: .top)
        }
        .background(Color(.panel))
    }

    private static let heading = DaylightFont(size: 32, lineHeight: 40, weight: .bold, tracking: -0.86,
                                              textStyle: .largeTitle)

    @ViewBuilder
    private func banner(wide: Bool) -> some View {
        MacArtwork()
            .frame(height: wide ? 258 : 139)
            .overlay {
                LinearGradient(colors: [Color(.panel).opacity(0.35), .clear],
                               startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45))
            }
        Image(.daylightIcon)
            .resizable()
            .frame(width: wide ? 105 : 92, height: wide ? 105 : 92)
            .shadow(color: Color(red: 16 / 255, green: 25 / 255, blue: 39 / 255).opacity(0.27), radius: 7, y: 6)
            .padding(.top, -55)
            .accessibilityHidden(true)
    }
}

#Preview("Welcome") {
    RootView(model: Scenario.firstRun.makeModel(), navigation: Scenario.firstRun.makeNavigation())
}

#Preview("Sunshine setup") {
    RootView(model: Scenario.sunshineSetup.makeModel(), navigation: Scenario.sunshineSetup.makeNavigation())
}
