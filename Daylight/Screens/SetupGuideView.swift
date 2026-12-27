import SwiftUI

/// Reopen the setup instructions without changing discovery, the welcome
/// preference, pairings or the account.
struct SetupGuideView: View {
    let device: DeviceKind
    @Binding var showsSunshineSetup: Bool

    var body: some View {
        ScrollView {
            SetupInstructions(device: device, showsSunshineSetup: $showsSunshineSetup)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.panel))
        .navigationTitle("Setup Guide")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private enum SetupTab {
    case local, internet
}

/// Each visit starts on the local steps. Reading either tab or opening help
/// leaves the model alone. Only Welcome supplies a Continue action.
struct SetupInstructions: View {
    let device: DeviceKind
    @Binding var showsSunshineSetup: Bool
    var wide = false
    var onContinue: (() -> Void)?

    @State private var tab = SetupTab.local
    @State private var showsInternetHelp = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("Connection type", selection: $tab) {
                Text("Local network").tag(SetupTab.local)
                Text("Over the internet").tag(SetupTab.internet)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: Layout.readableWidth)
            .padding(.horizontal, 16)

            introduction
                .daylightFont(DaylightFont(size: 16, lineHeight: 21, weight: .regular, tracking: -0.18, textStyle: .callout))
                .foregroundStyle(Color(.detail))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: wide ? 590 : 324)
                .padding(.horizontal, 22)
                .padding(.top, wide ? 3 : 10)
                .padding(.bottom, wide ? 11 : 12)

            SetupSteps(device: device, tab: tab, welcome: onContinue != nil, wide: wide)

            if let onContinue {
                footnote
                    .daylightFont(.footnote)
                    .foregroundStyle(Color(.detail))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: Layout.readableWidth)
                    .padding(.horizontal, 21)
                    .padding(.top, 12)
                Spacer(minLength: wide ? 24 : 12)
                VStack(spacing: 1) {
                    Button("Continue", action: onContinue)
                        .buttonStyle(.pill(.large, padding: nil))
                    help
                }
                .frame(maxWidth: Layout.readableWidth)
                .padding(.horizontal, 24)
            } else {
                tips
                    .frame(maxWidth: Layout.readableWidth - 20, alignment: .leading)
                    .padding(.horizontal, 26)
                    .padding(.top, 20)
                help.padding(.top, 12)
            }
        }
    }

    @ViewBuilder private var introduction: some View {
        switch tab {
        case .local:
            Text("Keep your \(device.rawValue) and Mac on the same network. No account needed.")
                .frame(minHeight: 44)
        case .internet:
            Button {
                tab = .local
            } label: {
                let local = Text("Local network").fontWeight(.semibold).foregroundStyle(Color(.link))
                Text("Pair once using the \(local) steps. Then sign in on both devices.")
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the local pairing steps.")
        }
    }

    private var footnote: Text {
        switch tab {
        case .local:
            Text("For Apple silicon Macs with macOS 14 or later.")
        case .internet:
            Text("On the same network, your Mac may appear only under \(emphasis("On this network")).")
        }
    }

    @ViewBuilder private var help: some View {
        switch tab {
        case .local:
            SetupHelpButton(tab: .local, isPresented: $showsSunshineSetup)
        case .internet:
            SetupHelpButton(tab: .internet, isPresented: $showsInternetHelp)
        }
    }

    @ViewBuilder private var tips: some View {
        switch tab {
        case .local:
            tip("Can’t see your Mac?",
                Text("Keep Daylight open on your Mac. Allow screen recording and keyboard and mouse control if prompted. If macOS asks you to reopen Daylight, click \(emphasis("Start Hosting")) again."))
        case .internet:
            VStack(alignment: .leading, spacing: 16) {
                tip("Where’s my Mac?",
                    Text("On the same network, your Mac may appear only under \(emphasis("On this network")). Switch networks to test the internet connection."))
                Text("Internet connections require Daylight for Mac. Sunshine works on the local network only.")
                    .daylightFont(.footnote)
                    .foregroundStyle(Color(.detail))
            }
        }
    }
}

@MainActor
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

private func emphasis(_ words: LocalizedStringKey) -> Text {
    Text(words).fontWeight(.semibold).foregroundStyle(Color(.text))
}

private struct SetupSteps: View {
    let device: DeviceKind
    let tab: SetupTab
    let welcome: Bool
    let wide: Bool
    @ScaledMetric(relativeTo: .footnote) private var circle: CGFloat = 25

    var body: some View {
        VStack(spacing: 0) {
            switch tab {
            case .local:
                localSteps
            case .internet:
                internetSteps
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: Layout.readableWidth)
        .card()
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var localSteps: some View {
        step(1, "Install the free Mac app",
             Text("On your Mac, visit \(emphasis("daylight-rd.app")) and click \(emphasis("Download for Mac")). Unzip the file and move Daylight to Applications."),
             shareDownload: true)
        RowDivider()
        step(2, "Start hosting on your Mac",
             Text("Open \(emphasis("Host This Mac")) in Daylight. Turn on \(emphasis("Show on Local Network")), then click \(emphasis("Start Hosting")). Follow the permission prompts."))
        RowDivider()
        step(3, "Pair this \(device.rawValue)",
             Text("Allow Local Network access. Tap \(emphasis("Pair")) next to your Mac. On your Mac, enter the PIN and click \(emphasis("Pair & Allow"))."))
    }

    @ViewBuilder private var internetSteps: some View {
        step(1, "Sign in on your Mac",
             Text("In Daylight’s sidebar, click \(emphasis("Sign in with Apple")). Keep your Mac awake and leave Daylight open with hosting turned on."))
        RowDivider()
        let settings = welcome
            ? Text("After pairing, tap \(emphasis("Done")) and open Daylight’s \(emphasis("Settings")).")
            : Text("In Daylight, open \(emphasis("Settings")).")
        step(2, "Sign in on this \(device.rawValue)",
             Text("\(settings) Under \(emphasis("Connect from anywhere")), tap \(emphasis("Sign in with Apple")). Use the same Apple Account as on your Mac."))
        RowDivider()
        let network = device == .iPad
            ? Text("Join a different Wi‑Fi network or use mobile data if available.")
            : Text("Switch to mobile data or join a different Wi‑Fi network.")
        step(3, "Test it before you leave",
             Text("\(network) In Daylight, find your Mac under \(emphasis("On your account")) and tap \(emphasis("Connect"))."))
    }

    private func step(_ number: Int, _ title: LocalizedStringKey, _ detail: Text, shareDownload: Bool = false) -> some View {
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
                if shareDownload {
                    downloadLink
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, wide ? 6 : 0)
        .padding(.top, wide ? 20 : 12)
        .padding(.bottom, (wide ? 20 : 13) - (shareDownload ? 9 : 0))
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

private struct SetupHelpButton: View {
    let tab: SetupTab
    @Binding var isPresented: Bool

    var body: some View {
        Button { isPresented = true } label: {
            Text(tab == .local ? "Using Sunshine instead?" : "Can’t connect?")
        }
        .buttonStyle(.text)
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
            Text(tab == .local ? "Connect with Sunshine" : "Can’t connect?")
                .daylightFont(DaylightFont(size: 24, lineHeight: 29, weight: .bold, tracking: -0.5, textStyle: .title2))
                .foregroundStyle(Color(.text))
                .accessibilityAddTraits(.isHeader)
            switch tab {
            case .local:
                Text("Already running Sunshine? You can skip the Mac app.")
                Text("Start Sunshine on your computer and join the same network. Tap \(emphasis("Pair")) beside the computer in Daylight. Enter the PIN on Sunshine’s \(emphasis("PIN")) page.")
            case .internet:
                tip("Haven’t paired yet?",
                    Text("Join the same network as your Mac and follow the \(emphasis("Local network")) steps. Signing in alone won’t pair your devices."))
                tip("Can’t see your Mac?",
                    Text("Check that you signed in with the same Apple Account in Daylight on both devices. A nearby Mac may appear only under \(emphasis("On this network"))."))
                tip("Mac offline?",
                    Text("Wake your Mac and open Daylight. Click \(emphasis("Start Hosting")) if hosting is off."))
                tip("Still having trouble?",
                    Text("If the list won’t load, tap \(emphasis("Try Again")). Some networks block direct connections. Try another network."))
            }
            Button(tab == .local ? "Got it" : "Done") { isPresented = false }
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
