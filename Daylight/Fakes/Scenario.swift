import Foundation

/// The states the screens are shown in, made of fakes and the sample
/// Macs, for previews, tests, screenshots and debug builds launched with
/// `-scenario`. Nothing here touches a real Mac, account or network.
enum Scenario: String, CaseIterable, Sendable {
    /// The whole app on sample Macs: Welcome on the first launch, then
    /// Studio Mac on this network, which pairs and connects after a moment.
    case demo
    /// Welcome (Main).
    case firstRun
    /// Welcome with the alternative Sunshine instructions open.
    case sunshineSetup
    /// Setup Guide reopened over the sample paired computers in Settings.
    case setupGuide
    /// Looking for Macs on this network (MacsLoading).
    case looking
    /// Studio Mac found, not paired (Macs).
    case macFound
    /// Studio Mac paired here, MacBook Air elsewhere (MacsReady).
    case paired
    /// Signed in at home (MacsSignedIn).
    case signedIn
    /// Signed in away from home (MacsAway).
    case away
    /// The account session expired (Expired).
    case expired
    /// The account's list can't be loaded (MacsOffline).
    case accountUnavailable
    /// A computer that says it's Studio Mac but can't be verified (4c-1).
    case notVerified
    /// The same while Studio Mac is online on the account (4c-3).
    case notVerifiedOnline
    /// The same while Studio Mac is on the account, but not online (4c-4).
    case notVerifiedNotOnline
    /// The same while the account's list can't be loaded (4c-5).
    case notVerifiedAccountUnavailable
    /// No Macs found (MacsEmpty).
    case noMacs
    /// Local Network off, signed out (LocalDenied).
    case localNetworkOff
    /// Local Network off, signed in (MacsLocalOff).
    case localNetworkOffSignedIn
    /// Pair's first step (PairStart).
    case pairStart
    /// Pair Again's first step (4c-2).
    case pairAgain
    /// Pair Again's first step when Studio Mac is on the account too (4c-6).
    case pairAgainOnAccount
    /// Pair's PIN (PairPIN).
    case pairPIN
    /// The PIN expired (PairFailed).
    case pairFailed
    /// Studio Mac is paired (Paired).
    case pairDone
    /// Studio Mac and a computer running Sunshine found, neither paired.
    case sunshineFound
    /// Pair's first step with the computer running Sunshine.
    case pairSunshine
    /// The same when it no longer accepts this device.
    case pairSunshineAgain
    /// Its PIN.
    case pairSunshinePIN
    /// The PIN entered in Sunshine didn't match.
    case pairSunshineFailed
    /// The computer running Sunshine is paired.
    case pairSunshineDone
    /// Settings with both Macs and the computer running Sunshine paired.
    case settingsSunshine
    /// Forget's confirmation for the computer running Sunshine.
    case forgetSunshine
    /// Enter Address (EnterAddress).
    case enterAddress
    /// Nothing answered at the address.
    case addressNotFound
    /// Connecting (Connecting).
    case connecting
    /// Couldn't connect (ConnectError).
    case connectError
    /// Couldn't connect to a Mac that is on this network but didn't answer
    /// (4f).
    case connectNoAnswer
    /// The Mac ended the session (Ended).
    case sessionEnded
    /// Settings, signed out (Settings).
    case settings
    /// Settings, signed in (SettingsSignedIn).
    case settingsSignedIn
    /// Delete Account's confirmation (DeleteAccount).
    case deleteAccount
    /// Settings while the account is being deleted (5a).
    case settingsDeleting
    /// Settings when Sign in with Apple didn't work, which no board draws.
    case signInFailed
    /// Macs when signing in again there didn't work, which no board draws.
    case signInAgainFailed
    /// Settings when deleting the account didn't work, which no board draws.
    case deleteFailed
    /// Settings when deleting the account was confirmed with a different
    /// Apple Account (4g).
    case deleteWithDifferentAccount
    /// Settings when nobody knows whether the account was deleted (5b).
    case deleteUnconfirmed
    /// Settings after that, until Daylight finds out (5c).
    case settingsUnconfirmed
    /// Settings when the account is still there after a deletion whose
    /// answer was lost (5e).
    case accountStillThere
    /// Settings when this device turned out to be signed out as it deleted
    /// the account (5f).
    case deleteNotSignedIn
    /// Macs when a later check found that the account was deleted (5d).
    case accountDeleted
    /// Studio Mac's settings (MacDetail).
    case macDetail
    /// Studio Mac's settings with a manual bitrate (MacDetail, Manual).
    case macDetailManual
    /// Studio Mac's resolution (PictureResolution).
    case pictureResolution
    /// The pointer mode a desktop opens in, which no board draws.
    case pointer
    /// Licences, and the longest of them.
    case licences, licenceText
    /// Forget's confirmation (ForgetMac).
    case forgetMac
    /// Studio Mac's settings when it couldn't be forgotten, which no board
    /// draws.
    case forgetFailed
    /// The desktop with its toolbar (Desktop).
    case desktop
    /// Touch Controls over the desktop (Gestures).
    case touchControls
    /// The keyboard and its key row, with Command latched (DesktopKeyboard).
    case desktopKeyboard
    /// The desktop once its toolbar has hidden, with the grabber that brings
    /// it back, which no board draws.
    case toolbarHidden
    /// The key row with fn on, showing F1 to F12, which no board draws.
    case functionKeys
    /// The desktop of the computer running Sunshine, with its toolbar.
    case desktopSunshine
    /// The same with the keyboard and its key row, with ctrl latched.
    case keyboardSunshine
    /// The computer running Sunshine shows another application.
    case sunshineOtherApp
    /// Sunshine couldn't start the desktop.
    case sunshineDidNotStart
    /// Sunshine no longer accepts this device.
    case sunshineRemoved
    /// The connection to the computer running Sunshine was lost.
    case sunshineLost
    /// Clipboard & Files over the desktop, with a file on its way and one
    /// arrived (Sharing).
    case sharing
    /// Clipboard & Files while the Mac hasn't yet said what it allows,
    /// which no board draws.
    case sharingChecking
    /// Clipboard & Files when the Mac allows this device nothing, which no
    /// board draws.
    case sharingOff
    /// Clipboard & Files when the Mac allows only what comes from it, which
    /// no board draws.
    case sharingFromMac
    /// Clipboard & Files when the Mac allows only what goes to it, which no
    /// board draws.
    case sharingToMac
    /// Clipboard & Files when sharing can't be reached, which no board
    /// draws.
    case sharingUnreachable
    /// Clipboard & Files with files in states the Sharing board doesn't
    /// draw.
    case sharingTransfers
    /// Clipboard & Files with files that didn't arrive, which no board
    /// draws.
    case sharingTransferProblems
    /// Clipboard & Files once sharing has stopped, with the Sharing
    /// board's files, which no board draws.
    case sharingStopped

    /// An app model in this scenario's state.
    @MainActor
    func makeModel() -> AppModel {
        prepare().model
    }

    /// Where the screens are in this scenario's Settings.
    @MainActor
    func makeNavigation() -> AppNavigation {
        let studio = SampleMacs.studioID
        switch self {
        case .demo, .firstRun, .looking, .macFound, .paired, .signedIn, .away, .expired, .accountUnavailable,
             .notVerified, .notVerifiedOnline, .notVerifiedNotOnline, .notVerifiedAccountUnavailable, .noMacs,
             .localNetworkOff, .localNetworkOffSignedIn, .pairStart, .pairAgain, .pairAgainOnAccount, .pairPIN,
             .pairFailed, .pairDone, .sunshineFound, .pairSunshine, .pairSunshineAgain, .pairSunshinePIN,
             .pairSunshineFailed, .pairSunshineDone, .enterAddress, .addressNotFound, .connecting, .connectError, .connectNoAnswer,
             .sessionEnded, .signInAgainFailed, .accountDeleted, .sunshineOtherApp, .sunshineDidNotStart,
             .sunshineRemoved, .sunshineLost:
            return AppNavigation()
        case .sunshineSetup:
            let navigation = AppNavigation()
            navigation.showsSunshineSetup = true
            return navigation
        case .setupGuide:
            return AppNavigation(showsSettings: true, settingsPath: [.setupGuide])
        case .desktop, .desktopSunshine:
            // The toolbar stays, rather than hiding after a few seconds.
            return AppNavigation(desktop: DesktopChrome(sleep: { _ in try await suspendUntilCancelled() }))
        case .touchControls:
            return AppNavigation(desktop: DesktopChrome(sheet: .controls, sleep: { _ in try await suspendUntilCancelled() }))
        case .desktopKeyboard:
            return AppNavigation(desktop: DesktopChrome(isTyping: true, keyRow: KeyRow(latched: .command)))
        case .keyboardSunshine:
            return AppNavigation(desktop: DesktopChrome(isTyping: true, keyRow: KeyRow(latched: .control)))
        case .toolbarHidden:
            // The toolbar hides at once, rather than after a few seconds.
            return AppNavigation(desktop: DesktopChrome(sleep: { _ in }))
        case .functionKeys:
            return AppNavigation(desktop: DesktopChrome(isTyping: true, keyRow: KeyRow(showsFunctionKeys: true)))
        case .sharing, .sharingChecking, .sharingOff, .sharingFromMac, .sharingToMac, .sharingUnreachable,
             .sharingTransfers, .sharingTransferProblems, .sharingStopped:
            return AppNavigation(desktop: DesktopChrome(sheet: .sharing, sleep: { _ in try await suspendUntilCancelled() }))
        case .settings, .settingsSignedIn, .settingsDeleting, .signInFailed, .deleteFailed,
             .deleteWithDifferentAccount, .deleteUnconfirmed, .settingsUnconfirmed, .accountStillThere,
             .deleteNotSignedIn, .settingsSunshine:
            return AppNavigation(showsSettings: true)
        case .deleteAccount:
            return AppNavigation(showsSettings: true, settingsConfirmation: .deleteAccount)
        case .macDetail, .macDetailManual, .forgetFailed:
            return AppNavigation(showsSettings: true, settingsPath: [.mac(studio)])
        case .pictureResolution:
            return AppNavigation(showsSettings: true, settingsPath: [.mac(studio), .resolution(studio)])
        case .pointer:
            return AppNavigation(showsSettings: true, settingsPath: [.pointer])
        case .licences:
            return AppNavigation(showsSettings: true, settingsPath: [.licences])
        case .licenceText:
            return AppNavigation(showsSettings: true, settingsPath: [.licences, .licence(.moonlight)])
        case .forgetMac:
            return AppNavigation(showsSettings: true, settingsPath: [.mac(studio)],
                                 settingsConfirmation: .forget(studio))
        case .forgetSunshine:
            return AppNavigation(showsSettings: true, settingsPath: [.mac(SampleMacs.linuxID)],
                                 settingsConfirmation: .forget(SampleMacs.linuxID))
        }
    }

    /// An app model, and a task that ends once the model reaches this
    /// scenario's state.
    @MainActor
    func prepare(device: DeviceKind = .current) -> (model: AppModel, ready: Task<Void, Never>) {
        let setup = setup
        // The demo shows a new PIN on each Try Again, as the app does.
        let pairing = FakePairingService(setup.pairs, outcome: setup.pairing,
                                         pins: self == .demo ? SampleMacs.demoPINs : [SampleMacs.pin])
        pairing.cannotForget = setup.cannotForget
        pairing.removedThisDevice = setup.removedThisDevice
        let discovery = FakeDiscoveryService(setup.nearby, macsAtAddresses: setup.macsAtAddresses, pairing: pairing)
        let account = FakeAccountService(signedIn: setup.signedIn, unconfirmedDeletion: setup.laterCheck != nil,
                                         macs: setup.accountMacs)
        // Unless the scenario says otherwise, a check can't find out.
        account.checkResult = setup.laterCheck ?? .unconfirmed
        account.deleteAnswer.holds = setup.deletesAccount
        account.signInResult = setup.signIn
        account.deleteResult = setup.deletion
        let connections = FakeConnectionService(outcome: setup.connection)
        let startsOnWelcome = self == .firstRun || self == .sunshineSetup
        let preferences: any Preferences
        if self == .demo {
            preferences = StoredPreferences(.standard)
        } else {
            let fake = FakePreferences(hasSeenWelcome: !startsOnWelcome)
            fake.pictureSettings = setup.pictures
            preferences = fake
        }
        let model = AppModel(device: device, discovery: discovery, pairing: pairing, account: account,
                             connections: connections, preferences: preferences, clipboard: FakeClipboard(),
                             networkPaths: FakeNetworkPaths(), timing: Timing(search: setup.search))
        guard self != .demo, !startsOnWelcome else { return (model, Task {}) }
        model.becameActive()
        // A search that ends at once is part of the state; a long one isn't.
        let search = setup.search == .zero ? model.searchTimer : nil
        let ready = setup.start(model, connections)
        let deleting = setup.deletesAccount ? Task {
            Task { await model.deleteAccount() }
            await account.deleteAnswer.untilSomeoneWaits()
        } : nil
        return (model, Task {
            await search?.value
            await ready?.value
            await deleting?.value
        })
    }

    private struct Setup {
        var nearby: DiscoveryUpdate? = .found([SampleMacs.studio])
        var macsAtAddresses: [String: NearbyMac] = [:]
        var pairs: [PairedMac] = []
        var pairing: FakePairingService.Outcome = .accept
        /// Whether pairings can't be removed.
        var cannotForget = false
        /// The paired Macs that removed this device, so what answers as them
        /// can't be verified.
        var removedThisDevice: Set<MacID> = []
        var signedIn = false
        var accountMacs: AccountMacsUpdate?
        var connection: FakeConnectionService.Outcome = .connect
        /// The paired Macs' picture settings that were changed.
        var pictures: [MacID: PictureSettings] = [:]
        /// How long Macs looks before it says what it didn't find. Long
        /// enough to keep a screen still, or nothing at all.
        var search: Duration = .zero
        /// Whether Delete Account is under way, waiting on the account's
        /// service, which never answers.
        var deletesAccount = false
        /// How signing in and deleting the account end.
        var signIn: Result<Void, AccountError> = .success(())
        var deletion: Result<AccountDeletion, AccountError> = .success(.deleted)
        /// What checking a deletion from before the app was opened finds, if
        /// one is unconfirmed.
        var laterCheck: AccountDeletion?
        /// Puts the model in the scenario's state, returning a task that
        /// ends when it gets there.
        var start: @MainActor (AppModel, FakeConnectionService) -> Task<Void, Never>? = { _, _ in nil }
    }

    private static let stillForADay: Duration = .seconds(86_400)
    private static let bothPaired = [SampleMacs.pairedStudio, SampleMacs.pairedAir]
    /// A file on its way to the Mac, as on the Sharing board.
    static let sending = FileTransfer(id: 1, name: "Budget 2027.xlsx", direction: .sending, state: .moving(0.62))
    /// A file that arrived from the Mac, as on the Sharing board. Nothing is
    /// saved there.
    static let received = FileTransfer(id: 2, name: "Screenshot 10.42.png", direction: .receiving, state: .done,
                                       savedAt: ReceivedFolder.url.appending(path: "Screenshot 10.42.png"))

    /// Files in the states the Sharing board doesn't draw.
    static let otherTransfers = [
        FileTransfer(id: 3, name: "Trip Photos.zip", direction: .receiving, state: .moving(0.4)),
        FileTransfer(id: 4, name: "Invoice 2041.pdf", direction: .sending, state: .done),
        FileTransfer(id: 5, name: "Keynote Draft.key", direction: .sending, state: .cancelled),
    ]
    /// Files that didn't arrive.
    static let transferProblems = [
        FileTransfer(id: 6, name: "Site Plan.pdf", direction: .sending, state: .failed),
        FileTransfer(id: 7, name: "Recording 09.15.m4a", direction: .receiving, state: .failed),
        FileTransfer(id: 8, name: "Taxes 2026.zip", direction: .sending, state: .declined),
    ]

    /// Studio Mac's desktop, whose session reports `updates` as sharing
    /// starts.
    private static func sharing(_ updates: [SharingUpdate]) -> Setup {
        Setup(pairs: bothPaired, start: { model, connections in
            connections.sharing = updates
            model.connect(to: SampleMacs.studio.id)
            return model.connectTask
        })
    }

    /// Studio Mac paired, and a computer on this network that says it's
    /// Studio Mac but can't be verified, signed in if the account reports
    /// anything.
    private static func notVerified(_ accountMacs: AccountMacsUpdate? = nil) -> Setup {
        Setup(pairs: [SampleMacs.pairedStudio], removedThisDevice: [SampleMacs.studioID], signedIn: accountMacs != nil,
              accountMacs: accountMacs)
    }

    /// Signed in with both Macs on the account, once Delete Account has
    /// ended with `deletion`.
    private static func deleting(endsWith deletion: Result<AccountDeletion, AccountError>) -> Setup {
        Setup(pairs: bothPaired, signedIn: true,
              accountMacs: .macs([SampleMacs.onAccount(SampleMacs.studio), SampleMacs.onAccount(SampleMacs.air)]),
              deletion: deletion, start: { model, _ in Task { await model.deleteAccount() } })
    }

    private var setup: Setup {
        let studio = SampleMacs.studio
        let linux = SampleMacs.linux
        switch self {
        case .demo:
            return Setup(macsAtAddresses: [SampleMacs.address: SampleMacs.studioAtAddress],
                         pairing: .acceptAfter(.seconds(4)), connection: .connectAfter(.seconds(2)),
                         search: .seconds(10))
        case .firstRun, .sunshineSetup:
            return Setup()
        case .looking:
            return Setup(nearby: nil, search: Self.stillForADay)
        case .macFound:
            return Setup(search: Self.stillForADay)
        case .paired, .settings, .setupGuide, .macDetail, .pictureResolution, .pointer, .licences, .licenceText, .forgetMac:
            return Setup(pairs: Self.bothPaired)
        case .forgetFailed:
            return Setup(pairs: Self.bothPaired, cannotForget: true, start: { model, _ in
                model.forget(studio.id)
                return nil
            })
        case .macDetailManual:
            return Setup(pairs: Self.bothPaired,
                         pictures: [studio.id: PictureSettings(bitrate: .manual(mbps: Bitrate.manualStart))])
        case .signedIn, .settingsSignedIn, .deleteAccount:
            return Setup(pairs: Self.bothPaired, signedIn: true,
                         accountMacs: .macs([SampleMacs.onAccount(studio), SampleMacs.onAccount(SampleMacs.air)]))
        case .settingsDeleting:
            return Setup(pairs: Self.bothPaired, signedIn: true,
                         accountMacs: .macs([SampleMacs.onAccount(studio), SampleMacs.onAccount(SampleMacs.air)]),
                         deletesAccount: true)
        case .signInFailed:
            return Setup(pairs: Self.bothPaired, signIn: .failure(.failed), start: { model, _ in Task { await model.signIn() } })
        case .signInAgainFailed:
            return Setup(pairs: Self.bothPaired, signedIn: true, accountMacs: .expired, signIn: .failure(.failed),
                         start: { model, _ in Task { await model.signIn() } })
        case .deleteFailed:
            return Self.deleting(endsWith: .failure(.failed))
        case .deleteWithDifferentAccount:
            return Self.deleting(endsWith: .failure(.differentAppleAccount))
        case .deleteUnconfirmed:
            return Self.deleting(endsWith: .success(.unconfirmed))
        case .settingsUnconfirmed:
            var setup = Self.deleting(endsWith: .success(.unconfirmed))
            setup.start = { model, _ in
                Task {
                    await model.deleteAccount()
                    if let alert = model.accountAlert { model.dismissAccountAlert(alert) }
                }
            }
            return setup
        case .accountStillThere:
            return Self.deleting(endsWith: .success(.stillThere))
        case .deleteNotSignedIn:
            return Self.deleting(endsWith: .failure(.notSignedIn))
        case .accountDeleted:
            return Setup(pairs: Self.bothPaired, signedIn: true,
                         accountMacs: .macs([SampleMacs.onAccount(studio), SampleMacs.onAccount(SampleMacs.air)]),
                         laterCheck: .deleted, start: { model, _ in model.deletionCheck })
        case .away:
            return Setup(nearby: .found([]), pairs: Self.bothPaired, signedIn: true,
                         accountMacs: .macs([SampleMacs.onAccount(studio),
                                             SampleMacs.onAccount(SampleMacs.air, online: false)]))
        case .expired:
            return Setup(pairs: Self.bothPaired, signedIn: true, accountMacs: .expired)
        case .accountUnavailable:
            return Setup(pairs: Self.bothPaired, signedIn: true, accountMacs: .unavailable)
        case .notVerified:
            return Self.notVerified()
        case .notVerifiedOnline:
            return Self.notVerified(.macs([SampleMacs.onAccount(studio)]))
        case .notVerifiedNotOnline:
            return Self.notVerified(.macs([SampleMacs.onAccount(studio, online: false)]))
        case .notVerifiedAccountUnavailable:
            return Self.notVerified(.unavailable)
        case .noMacs:
            return Setup(nearby: .found([]))
        case .localNetworkOff:
            return Setup(nearby: .localNetworkDenied, pairs: Self.bothPaired)
        case .localNetworkOffSignedIn:
            return Setup(nearby: .localNetworkDenied, pairs: Self.bothPaired, signedIn: true,
                         accountMacs: .macs([SampleMacs.onAccount(studio),
                                             SampleMacs.onAccount(SampleMacs.air, online: false)]))
        case .pairStart:
            return Setup(search: Self.stillForADay, start: { model, _ in
                model.startPairing(studio.id)
                return nil
            })
        case .pairAgain, .pairAgainOnAccount:
            var setup = Self.notVerified(self == .pairAgainOnAccount ? .macs([SampleMacs.onAccount(studio)]) : nil)
            setup.start = { model, _ in
                model.pairAgain(studio.id)
                return nil
            }
            return setup
        case .pairPIN, .pairFailed, .pairDone:
            let outcome: FakePairingService.Outcome = switch self {
            case .pairPIN: .wait
            case .pairFailed: .fail(.expired)
            default: .accept
            }
            let waits = self == .pairPIN
            return Setup(pairing: outcome, search: Self.stillForADay, start: { model, _ in
                model.startPairing(studio.id)
                model.continuePairing()
                return waits ? nil : model.pairingTask
            })
        case .sunshineFound:
            return Setup(nearby: .found([studio, linux]), search: Self.stillForADay)
        case .settingsSunshine, .forgetSunshine:
            return Setup(nearby: .found([studio, linux]), pairs: Self.bothPaired + [SampleMacs.pairedLinux])
        case .pairSunshine:
            return Setup(nearby: .found([studio, linux]), search: Self.stillForADay, start: { model, _ in
                model.startPairing(linux.id)
                return nil
            })
        case .pairSunshineAgain:
            return Setup(nearby: .found([linux]), pairs: [SampleMacs.pairedLinux],
                         removedThisDevice: [linux.id], start: { model, _ in
                             model.pairAgain(linux.id)
                             return nil
                         })
        case .pairSunshinePIN, .pairSunshineFailed, .pairSunshineDone:
            let outcome: FakePairingService.Outcome = switch self {
            case .pairSunshinePIN: .wait
            case .pairSunshineFailed: .fail(.wrongPIN)
            default: .accept
            }
            let waits = self == .pairSunshinePIN
            return Setup(nearby: .found([studio, linux]), pairing: outcome, search: Self.stillForADay,
                         start: { model, _ in
                             model.startPairing(linux.id)
                             model.continuePairing()
                             return waits ? nil : model.pairingTask
                         })
        case .enterAddress, .addressNotFound:
            let lookUp = self == .addressNotFound
            return Setup(nearby: .found([]), search: Self.stillForADay, start: { model, _ in
                model.enterAddress()
                guard lookUp else { return nil }
                model.findMac(at: SampleMacs.address)
                return model.lookupTask
            })
        case .connecting, .connectError, .connectNoAnswer:
            let outcome: FakeConnectionService.Outcome = switch self {
            case .connecting: .wait
            case .connectError: .fail(.notFound)
            default: .fail(.noAnswer)
            }
            let waits = self == .connecting
            return Setup(pairs: Self.bothPaired, connection: outcome, start: { model, _ in
                model.connect(to: studio.id)
                return waits ? nil : model.connectTask
            })
        case .desktop, .touchControls, .desktopKeyboard, .toolbarHidden, .functionKeys:
            return Setup(pairs: Self.bothPaired, start: { model, _ in
                model.connect(to: studio.id)
                return model.connectTask
            })
        case .desktopSunshine, .keyboardSunshine, .sunshineOtherApp, .sunshineDidNotStart, .sunshineRemoved,
             .sunshineLost:
            let outcome: FakeConnectionService.Outcome = switch self {
            case .sunshineOtherApp: .fail(.otherAppRunning)
            case .sunshineDidNotStart: .fail(.desktopDidNotStart)
            case .sunshineRemoved: .fail(.notPaired)
            default: .connect
            }
            let isLost = self == .sunshineLost
            return Setup(nearby: .found([studio, linux]), pairs: Self.bothPaired + [SampleMacs.pairedLinux],
                         connection: outcome, start: { model, connections in
                             model.connect(to: linux.id)
                             let connecting = model.connectTask
                             return Task {
                                 await connecting?.value
                                 if isLost { connections.session?.end(.lost) }
                             }
                         })
        case .sharing:
            return Self.sharing([.permissions(.all), .transfer(Self.sending), .transfer(Self.received)])
        case .sharingChecking:
            return Self.sharing([])
        case .sharingOff:
            return Self.sharing([.permissions([])])
        case .sharingFromMac:
            return Self.sharing([.permissions([.textFromMac, .filesFromMac])])
        case .sharingToMac:
            return Self.sharing([.permissions([.textToMac, .filesToMac])])
        case .sharingUnreachable:
            return Self.sharing([.unreachable])
        case .sharingTransfers:
            return Self.sharing([.permissions(.all)] + Self.otherTransfers.map(SharingUpdate.transfer))
        case .sharingTransferProblems:
            return Self.sharing([.permissions(.all)] + Self.transferProblems.map(SharingUpdate.transfer))
        case .sharingStopped:
            return Self.sharing([.permissions(.all), .transfer(Self.sending), .transfer(Self.received), .stopped])
        case .sessionEnded:
            return Setup(pairs: Self.bothPaired, start: { model, connections in
                model.connect(to: studio.id)
                let connecting = model.connectTask
                return Task {
                    await connecting?.value
                    connections.session?.end(.endedByHost)
                }
            })
        }
    }
}
