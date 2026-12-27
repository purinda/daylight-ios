import SwiftUI

enum DaylightWebsite {
    /// Link to the current download instead of pinning a release archive.
    static let macDownload = URL(string: "https://daylight-rd.app/")!
    static let privacy = URL(string: "https://daylight-rd.app/privacy/")!
    static let support = URL(string: "https://daylight-rd.app/support/")!
    static let sourceCode = URL(string: "https://github.com/purinda/daylight-ios")!
}

/// Settings (section 4.7): the account, the paired Macs, the desktop's
/// preferences and the name Macs show for this device. It opens over Macs,
/// and a paired Mac's settings, Resolution, Pointer and Licences open inside it.
struct SettingsScreen: View {
    let model: AppModel
    @Bindable var navigation: AppNavigation
    @ScaledMetric(relativeTo: .body) private var artSize: CGFloat = 28

    var body: some View {
        NavigationStack(path: $navigation.settingsPath) {
            ScrollView {
                VStack(spacing: 0) {
                    account
                    pairedMacs
                    desktop
                    thisDevice
                    SettingsSection(title: nil) {
                        NavigationLink(value: SettingsPage.setupGuide) {
                            SettingsRow(showsChevron: true) { Text("Setup Guide") }
                        }
                        .buttonStyle(.settingsRow)
                        RowDivider()
                        WebsiteRow(title: "Privacy Policy", destination: DaylightWebsite.privacy)
                        RowDivider()
                        WebsiteRow(title: "Contact Support", destination: DaylightWebsite.support)
                        RowDivider()
                        NavigationLink(value: SettingsPage.licences) {
                            SettingsRow(showsChevron: true) { Text("Licences") }
                        }
                        .buttonStyle(.settingsRow)
                    }
                    version
                }
                .frame(maxWidth: Layout.readableWidth)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .background(Color(.panel))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { navigation.showsSettings = false }
                }
            }
            .navigationDestination(for: SettingsPage.self) { page in
                destination(page)
            }
        }
        .accountAlert(model, isOnTop: navigation.settingsConfirmation == nil && model.forgetAlert == nil)
        .alert("Delete your Daylight account?", isPresented: asking(.deleteAccount)) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                Task { await model.deleteAccount() }
            }
        } message: {
            Text("This signs out every device that uses Daylight with your Apple Account and removes your Macs from the account. You’ll confirm with Sign in with Apple. Pairings stay, so Macs on the same Wi‑Fi still work.")
        }
        .alert(Text("Forget \(forgetting?.name ?? "")?"), isPresented: asking(forgetting.map { .forget($0.id) }),
               presenting: forgetting) { mac in
            Button("Cancel", role: .cancel) {}
            Button("Forget", role: .destructive) { forget(mac.id) }
        } message: { mac in
            switch mac.kind {
            case .mac:
                Text("Remove \(mac.name), its pairing and picture settings from this \(model.device.rawValue)? Paired Devices on \(mac.name) will stay unchanged.")
            case .sunshine:
                Text("Remove \(mac.name), its pairing and picture settings from this \(model.device.rawValue)? The device list in Sunshine will stay unchanged.")
            }
        }
        .alert(model.forgetAlert?.title ?? "",
               isPresented: Binding(get: { model.forgetAlert != nil }, set: { _ in }),
               presenting: model.forgetAlert) { alert in
            Button("OK", role: .cancel) { model.dismissForgetAlert() }
            Button("Try Again") {
                model.dismissForgetAlert()
                forget(alert.mac.id)
            }
            .keyboardShortcut(.defaultAction)
        } message: { alert in
            Text(alert.message)
        }
    }

    // MARK: Connect from Anywhere

    @ViewBuilder
    private var account: some View {
        switch model.account {
        case .signedIn:
            SettingsSection(title: "Connect from anywhere",
                            footer: accountFooter,
                            top: 14) {
                SettingsRow {
                    LabeledValue(Text("Apple Account"), value: model.deletionStage == .deleting ? Text("Deleting…") : Text("Signed in"))
                }
                RowDivider()
                Button {
                    Task { await model.signOut() }
                } label: {
                    SettingsRow { Text("Sign Out").foregroundStyle(Color(.link)) }
                }
                .buttonStyle(.settingsRow)
                .disabled(model.isDeletingAccount)
                RowDivider()
                Button {
                    // While a delete runs, this does nothing, as Sign Out does.
                    if !model.isDeletingAccount {
                        navigation.settingsConfirmation = .deleteAccount
                    }
                } label: {
                    SettingsRow { Text("Delete Account…").foregroundStyle(Color(.warning)) }
                }
                .buttonStyle(.settingsRow)
                .disabled(model.isDeletingAccount)
            }
        case .signedOut, .expired:
            // An expired session signs in again here, as on Macs.
            SettingsSection(title: "Connect from anywhere",
                            footer: Text("Use the Apple Account you use with Daylight on your Mac."),
                            top: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Sign in with Apple to connect to your paired Macs over the internet. On the same Wi‑Fi, Daylight works without an account.")
                        .daylightFont(.subheadline)
                        .foregroundStyle(Color(.text))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    AppleSignInButton { Task { await model.signIn() } }
                        .disabled(model.isSigningIn)
                }
                .padding(EdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16))
            }
        }
    }

    /// What signing out does, and what is known about a deletion.
    private var accountFooter: Text {
        switch model.deletionStage {
        case .idle, .confirming:
            Text("Paired Macs signed in with the same Apple Account can connect over the internet. Signing out keeps your pairings, and Macs on the same Wi‑Fi still work.")
        case .deleting:
            Text("Deleting your account can take over a minute. You can keep using Daylight.")
        case .unconfirmed:
            Text("Your account may already be deleted. Daylight will check when this \(model.device.rawValue) is online. Signing out keeps your pairings, and Macs on the same Wi‑Fi still work.")
        }
    }

    // MARK: Paired Macs

    @ViewBuilder
    private var pairedMacs: some View {
        let macs = model.pairedMacs
        if !macs.isEmpty {
            let onlyMacs = macs.allSatisfy { $0.kind == .mac }
            SettingsSection(title: onlyMacs ? "Paired Macs" : "Paired computers",
                            footer: Text(onlyMacs ? "Choose a Mac to change its picture settings or forget it."
                                : "Choose a computer to change its picture settings or forget it.")) {
                ForEach(Array(macs.enumerated()), id: \.element.id) { index, mac in
                    if index > 0 {
                        RowDivider()
                    }
                    NavigationLink(value: SettingsPage.mac(mac.id)) {
                        SettingsRow(showsChevron: true) {
                            HStack(spacing: 12) {
                                MacArtwork(cornerRadius: 7, lastScreen: model.lastScreens.image(for: mac.id))
                                    .frame(width: artSize, height: artSize)
                                Text(mac.name)
                            }
                        }
                    }
                    .buttonStyle(.settingsRow)
                }
            }
        }
    }

    // MARK: Desktop

    private var desktop: some View {
        SettingsSection(title: "Desktop") {
            NavigationLink(value: SettingsPage.pointer) {
                SettingsRow(showsChevron: true) {
                    LabeledValue(Text("Pointer"), value: Text(model.pointerMode.name))
                }
            }
            .buttonStyle(.settingsRow)
            RowDivider()
            SettingsRow {
                Toggle("Sound", isOn: Binding(get: { model.playsSound }, set: { model.setPlaysSound($0) }))
                    .tint(Color(.button))
            }
        }
    }

    // MARK: This iPhone

    private var thisDevice: some View {
        SettingsSection(title: "This \(model.device.rawValue)") {
            SettingsRow {
                LabeledValue(Text("Name on Macs"), value: Text(model.nameOnMacs))
            }
        }
    }

    /// The marketing version and build number come from the bundle.
    private var version: some View {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return Text("Daylight \(short) (\(build))")
            .daylightFont(.footnote)
            .foregroundStyle(Color(.detail))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 14)
    }

    // MARK: Pages

    @ViewBuilder
    private func destination(_ page: SettingsPage) -> some View {
        switch page {
        case .mac(let id):
            MacSettingsView(model: model, id: id) {
                navigation.settingsConfirmation = .forget(id)
            }
        case .resolution(let id):
            SettingsChoices(choices: Resolution.allCases, chosen: model.pictureSettings(for: id).resolution,
                            name: \.name,
                            footer: Text("For sharper text, match the remote desktop’s pixel dimensions. Set its display resolution separately on \(model.pairedMac(id)?.name ?? "")."))
            { resolution in
                model.setResolution(resolution, for: id)
                navigation.goBack()
            }
            .navigationTitle("Resolution")
            .navigationBarTitleDisplayMode(.inline)
        case .pointer:
            SettingsChoices(choices: PointerMode.allCases, chosen: model.pointerMode, name: \.name) { mode in
                model.setPointerMode(mode)
                navigation.goBack()
            }
            .navigationTitle("Pointer")
            .navigationBarTitleDisplayMode(.inline)
        case .setupGuide:
            SetupGuideView(device: model.device, showsSunshineSetup: $navigation.showsSunshineSetup)
        case .licences:
            LicencesView()
        case .licence(let licence):
            LicenceView(licence: licence)
        }
    }

    // MARK: Confirmations

    /// The paired Mac Forget asks about.
    private var forgetting: MacSummary? {
        guard case .forget(let id) = navigation.settingsConfirmation else { return nil }
        return model.pairedMac(id)
    }

    /// Whether `confirmation` is asking, for its alert. Closing the alert
    /// ends it.
    private func asking(_ confirmation: SettingsConfirmation?) -> Binding<Bool> {
        Binding(get: { confirmation != nil && navigation.settingsConfirmation == confirmation },
                set: { shown in
                    if !shown, navigation.settingsConfirmation == confirmation {
                        navigation.settingsConfirmation = nil
                    }
                })
    }

    /// Forget: the Mac's pages close, back to Settings, as it goes. They
    /// stay open, under an alert, if it couldn't be forgotten.
    private func forget(_ id: MacID) {
        if model.forget(id) { navigation.closePages(of: id) }
    }
}

#Preview("Settings, signed out") {
    SettingsScreen(model: Scenario.settings.makeModel(), navigation: Scenario.settings.makeNavigation())
}

#Preview("Settings, signed in") {
    SettingsScreen(model: Scenario.settingsSignedIn.makeModel(), navigation: Scenario.settingsSignedIn.makeNavigation())
}

#Preview("Delete account") {
    SettingsScreen(model: Scenario.deleteAccount.makeModel(), navigation: Scenario.deleteAccount.makeNavigation())
}

#Preview("Delete account, confirmed with a different Apple Account") {
    SettingsScreen(model: Scenario.deleteWithDifferentAccount.makeModel(),
                   navigation: Scenario.deleteWithDifferentAccount.makeNavigation())
}

#Preview("Deleting the account") {
    SettingsScreen(model: Scenario.settingsDeleting.makeModel(), navigation: Scenario.settingsDeleting.makeNavigation())
}

#Preview("Deletion not confirmed yet") {
    SettingsScreen(model: Scenario.settingsUnconfirmed.makeModel(),
                   navigation: Scenario.settingsUnconfirmed.makeNavigation())
}

#Preview("Studio Mac settings") {
    SettingsScreen(model: Scenario.macDetail.makeModel(), navigation: Scenario.macDetail.makeNavigation())
}

#Preview("Studio Mac settings, manual bitrate") {
    SettingsScreen(model: Scenario.macDetailManual.makeModel(), navigation: Scenario.macDetailManual.makeNavigation())
}

#Preview("Resolution") {
    SettingsScreen(model: Scenario.pictureResolution.makeModel(), navigation: Scenario.pictureResolution.makeNavigation())
}

#Preview("Pointer") {
    SettingsScreen(model: Scenario.pointer.makeModel(), navigation: Scenario.pointer.makeNavigation())
}

#Preview("Licences") {
    SettingsScreen(model: Scenario.licences.makeModel(), navigation: Scenario.licences.makeNavigation())
}

#Preview("A licence") {
    SettingsScreen(model: Scenario.licenceText.makeModel(), navigation: Scenario.licenceText.makeNavigation())
}

#Preview("Forget Studio Mac") {
    SettingsScreen(model: Scenario.forgetMac.makeModel(), navigation: Scenario.forgetMac.makeNavigation())
}
