import SwiftUI
import UIKit

/// Macs: the Macs on this network, on the account and paired elsewhere,
/// with what each can do (sections 4.1–4.3 and 4.6).
struct MacsScreen: View {
    let model: AppModel
    let openSettings: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        let macs = model.macs
        VStack(spacing: 0) {
            AppHeader(openSettings: openSettings)
            if macs.isLookingOnly {
                LookingForMacs()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        network(macs)
                        account(macs)
                        otherPaired(macs)
                    }
                    .frame(maxWidth: Layout.readableWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(Color(.panel))
        // "Daylight Settings" in a footnote opens Settings.
        .environment(\.openURL, OpenURLAction { url in
            guard url == MacsScreen.settingsLink else { return .systemAction }
            openSettings()
            return .handled
        })
    }

    /// The link behind “Daylight Settings” in footnotes, which their
    /// wording writes as daylight:settings.
    static let settingsLink = URL(string: "daylight:settings")!

    // MARK: On This Network

    @ViewBuilder
    private func network(_ macs: MacsList) -> some View {
        SectionHeader(title: "On this network", isFirst: true)
        switch macs.network {
        case .looking:
            LookingRow()
        case .macs(let cards):
            cardStack(cards, in: macs)
            switch macs.unverifiedNote {
            case .one(let name):
                Footnote(Text("This computer says it’s \(name), but it couldn’t be verified. The \(name) on your account is listed below."))
            case .several:
                Footnote(Text("These computers couldn’t be verified. The Macs on your account are listed below."))
            case nil:
                EmptyView()
            }
            if macs.suggestsEnterAddress {
                Footnote(Text("Macs appear here while Daylight on the Mac has Host This Mac turned on. Other computers appear while Sunshine is running on them."))
                Button("Enter Address…") { model.enterAddress() }
                    .buttonStyle(.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
            }
        case .noneFound:
            if macs.isEmpty {
                NothingFoundCard(device: model.device, tryAgain: { model.lookAgain() },
                                enterAddress: { model.enterAddress() })
                    .padding(.horizontal, 16)
                if macs.suggestsSignIn {
                    Footnote(Text("Away from home? Sign in with Apple in [Daylight Settings](daylight:settings) to connect to your paired Macs over the internet."),
                             top: 12)
                }
            } else {
                Text("No Macs found on this network.")
                    .daylightFont(.subheadline)
                    .foregroundStyle(Color(.detail))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
            }
        case .localNetworkOff:
            LocalNetworkOff(isFullCard: macs.isLocalNetworkOffOnly) { openAppSettings() }
                .padding(.horizontal, 16)
            if macs.isLocalNetworkOffOnly {
                Footnote(Text("Daylight uses Local Network only to find, pair and connect to your Macs."), top: 12)
            }
        }
    }

    // MARK: On Your Account

    @ViewBuilder
    private func account(_ macs: MacsList) -> some View {
        switch macs.account {
        case .hidden, .loading:
            EmptyView()
        case .macs(let cards, let footnote):
            SectionHeader(title: "On your account")
            cardStack(cards, in: macs)
            switch footnote {
            case .overTheInternet:
                Footnote(Text("These Macs connect over the internet."))
            case .whileHosting:
                Footnote(Text("Macs on your account connect over the internet while they’re hosting."))
            }
        case .expired:
            SectionHeader(title: "On your account")
            AccountMessage(text: "Your session has expired. Sign in with Apple to find Macs on your account.") {
                AppleSignInButton { Task { await model.signIn() } }
                    .disabled(model.isSigningIn)
            }
            Footnote(Text("Macs on this network still work without signing in."))
        case .unavailable(let retrying):
            SectionHeader(title: "On your account")
            AccountMessage(text: "Can’t load Macs on your account. Check your internet connection, then try again.") {
                Button { model.retryAccountMacs() } label: {
                    // The spinner takes the label's place, so the button
                    // keeps its size.
                    Text("Try Again")
                        .opacity(retrying ? 0 : 1)
                        .overlay {
                            if retrying { ProgressView() }
                        }
                }
                .buttonStyle(.pill(.medium, .secondary, padding: nil))
                .disabled(retrying)
                .accessibilityLabel(Text("Try Again"))
            }
            Footnote(Text("Macs on this network still work."))
        }
    }

    // MARK: Other Paired Macs

    @ViewBuilder
    private func otherPaired(_ macs: MacsList) -> some View {
        if !macs.otherPaired.isEmpty {
            // Only Macs connect over the internet.
            let connectAnywhere = macs.otherPaired.filter { $0.kind == .mac }
            SectionHeader(title: connectAnywhere == macs.otherPaired ? "Other paired Macs" : "Other paired computers")
            cardStack(macs.otherPaired, in: macs)
            if macs.suggestsSignIn, let only = connectAnywhere.first {
                if connectAnywhere.count == 1 {
                    Footnote(Text("To connect to \(only.name) from anywhere, sign in with Apple in [Daylight Settings](daylight:settings)."))
                } else {
                    Footnote(Text("To connect to these Macs from anywhere, sign in with Apple in [Daylight Settings](daylight:settings)."))
                }
            }
        }
    }

    private func cardStack(_ cards: [MacCard], in macs: MacsList) -> some View {
        VStack(spacing: 12) {
            ForEach(cards) { card in
                MacCardView(card: card, isLarge: macs.isLarge(card),
                            lastScreen: model.lastScreens.image(for: card),
                            pair: { model.startPairing(card.id) },
                            connect: { model.connect(to: card.id) },
                            pairAgain: { model.pairAgain(card.id) })
            }
        }
        .padding(.horizontal, 16)
    }

    /// Daylight's page in the Settings app, where Local Network is turned
    /// on.
    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

/// A message in On Your Account, with the one thing to do about it.
private struct AccountMessage<Action: View>: View {
    let text: LocalizedStringKey
    @ViewBuilder let action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text)
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.text))
                .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(16)
        .card()
        .padding(.horizontal, 16)
    }
}

#Preview("Looking") { RootView(model: Scenario.looking.makeModel(), navigation: Scenario.looking.makeNavigation()) }
#Preview("Mac found") { RootView(model: Scenario.macFound.makeModel(), navigation: Scenario.macFound.makeNavigation()) }
#Preview("Paired") { RootView(model: Scenario.paired.makeModel(), navigation: Scenario.paired.makeNavigation()) }
#Preview("Signed in") { RootView(model: Scenario.signedIn.makeModel(), navigation: Scenario.signedIn.makeNavigation()) }
#Preview("Away") { RootView(model: Scenario.away.makeModel(), navigation: Scenario.away.makeNavigation()) }
#Preview("Sign-in expired") { RootView(model: Scenario.expired.makeModel(), navigation: Scenario.expired.makeNavigation()) }
#Preview("Account list unavailable") { RootView(model: Scenario.accountUnavailable.makeModel(), navigation: Scenario.accountUnavailable.makeNavigation()) }
#Preview("Not verified") { RootView(model: Scenario.notVerified.makeModel(), navigation: Scenario.notVerified.makeNavigation()) }
#Preview("Not verified, online on the account") { RootView(model: Scenario.notVerifiedOnline.makeModel(), navigation: Scenario.notVerifiedOnline.makeNavigation()) }
#Preview("Not verified, not online on the account") { RootView(model: Scenario.notVerifiedNotOnline.makeModel(), navigation: Scenario.notVerifiedNotOnline.makeNavigation()) }
#Preview("Not verified, account list unavailable") { RootView(model: Scenario.notVerifiedAccountUnavailable.makeModel(), navigation: Scenario.notVerifiedAccountUnavailable.makeNavigation()) }
#Preview("No Macs found") { RootView(model: Scenario.noMacs.makeModel(), navigation: Scenario.noMacs.makeNavigation()) }
#Preview("Local Network off") { RootView(model: Scenario.localNetworkOff.makeModel(), navigation: Scenario.localNetworkOff.makeNavigation()) }
#Preview("Local Network off, signed in") { RootView(model: Scenario.localNetworkOffSignedIn.makeModel(), navigation: Scenario.localNetworkOffSignedIn.makeNavigation()) }
