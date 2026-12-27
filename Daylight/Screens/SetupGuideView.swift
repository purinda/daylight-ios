import SwiftUI

/// Reopen the setup instructions without changing discovery, the welcome
/// preference, pairings or the account. The same steps appear on Welcome.
struct SetupGuideView: View {
    let device: DeviceKind
    @Binding var showsSunshineSetup: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                SetupIntroduction(device: device)
                SetupSteps(device: device)
                    .padding(.top, 18)
                VStack(alignment: .leading, spacing: 20) {
                    tip("Can’t see your Mac?",
                        Text("Keep Daylight open on your Mac. Allow screen recording and keyboard and mouse control if prompted. If macOS asks you to reopen Daylight, click \(emphasis("Start Hosting")) again."))
                    tip("Connecting away from home?",
                        Text("Pair on the same network first. Then sign in to Daylight with the same Apple Account on both devices. Leave your Mac awake and hosting."))
                }
                .frame(maxWidth: Layout.readableWidth - 20, alignment: .leading)
                .padding(.horizontal, 26)
                .padding(.top, 20)
                SunshineSetupButton(isPresented: $showsSunshineSetup)
                    .padding(.top, 12)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.panel))
        .navigationTitle("Setup Guide")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tip(_ title: LocalizedStringKey, _ detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .daylightFont(.headline)
                .foregroundStyle(Color(.text))
                .accessibilityAddTraits(.isHeader)
            detail
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private func emphasis(_ words: LocalizedStringKey) -> Text {
    Text(words).fontWeight(.semibold).foregroundStyle(Color(.text))
}

struct SetupIntroduction: View {
    let device: DeviceKind
    var wide = false

    var body: some View {
        Text("Keep your \(device.rawValue) and Mac on the same network. No account needed.")
            .daylightFont(DaylightFont(size: 16, lineHeight: 21, weight: .regular, tracking: -0.18, textStyle: .callout))
            .foregroundStyle(Color(.detail))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: wide ? 590 : 324)
            .padding(.horizontal, 22)
    }
}

struct SetupSteps: View {
    let device: DeviceKind
    var wide = false
    @ScaledMetric(relativeTo: .footnote) private var circle: CGFloat = 25

    var body: some View {
        VStack(spacing: 0) {
            step(1, "Install the free Mac app",
                 Text("On your Mac, visit \(emphasis("daylight-rd.app")) and click \(emphasis("Download for Mac")). Unzip the file and move Daylight to Applications."))
            RowDivider()
            step(2, "Start hosting on your Mac",
                 Text("Open \(emphasis("Host This Mac")) in Daylight. Turn on \(emphasis("Show on Local Network")), then click \(emphasis("Start Hosting")). Follow the permission prompts."))
            RowDivider()
            step(3, "Pair this \(device.rawValue)",
                 Text("Allow Local Network access. Tap \(emphasis("Pair")) next to your Mac. On your Mac, enter the PIN and click \(emphasis("Pair & Allow"))."))
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: Layout.readableWidth)
        .card()
        .padding(.horizontal, 16)
    }

    private func step(_ number: Int, _ title: LocalizedStringKey, _ detail: Text) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number, format: .number)
                .daylightFont(.stepNumber)
                .foregroundStyle(.white)
                .frame(width: circle, height: circle)
                .background(Circle().fill(Color(.button)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .daylightFont(.headline)
                    .foregroundStyle(Color(.text))
                    .padding(.top, 1)
                    .padding(.bottom, 4)
                    .accessibilityLabel("Step \(number). \(Text(title))")
                    .accessibilityAddTraits(.isHeader)
                detail
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.detail))
                if number == 1 {
                    downloadLink
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, wide ? 6 : 0)
        .padding(.top, wide ? 20 : 12)
        .padding(.bottom, (wide ? 20 : 13) - (number == 1 ? 9 : 0))
    }

    private var downloadLink: some View {
        ShareLink(item: DaylightWebsite.macDownload,
                  preview: SharePreview("Daylight for Mac", image: Image(.daylightIcon))) {
            HStack(spacing: 6) {
                SymbolIcon("square.and.arrow.up", size: 16, box: 18)
                Text("Share download link")
                    .daylightFont(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color(.link))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SunshineSetupButton: View {
    @Binding var isPresented: Bool

    var body: some View {
        Button { isPresented = true } label: {
            Text("Using Sunshine instead?")
                .daylightFont(.subheadline.weight(.medium))
                .foregroundStyle(Color(.link))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresented) {
            ViewThatFits(in: .vertical) {
                instructions.fixedSize(horizontal: false, vertical: true)
                ScrollView { instructions }
            }
            .background(Color(.panel))
            .presentationBackground(Color(.panel))
            .presentationDragIndicator(.visible)
            .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect with Sunshine")
                .daylightFont(DaylightFont(size: 24, lineHeight: 29, weight: .bold, tracking: -0.5, textStyle: .title2))
                .foregroundStyle(Color(.text))
                .accessibilityAddTraits(.isHeader)
            Text("Already running Sunshine? You can skip the Mac app.")
            Text("Start Sunshine on your computer and join the same network. Tap \(emphasis("Pair")) beside the computer in Daylight. Enter the PIN on Sunshine’s \(emphasis("PIN")) page.")
            Button("Got it") { isPresented = false }
                .buttonStyle(.pill(.large, padding: nil))
        }
        .daylightFont(DaylightFont(size: 16, lineHeight: 22, weight: .regular, tracking: -0.18, textStyle: .callout))
        .foregroundStyle(Color(.detail))
        .frame(maxWidth: 500, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 36)
        .padding(.bottom, 24)
    }
}

#Preview("Setup Guide in Settings") {
    SettingsScreen(model: Scenario.setupGuide.makeModel(), navigation: Scenario.setupGuide.makeNavigation())
}
