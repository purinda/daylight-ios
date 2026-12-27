import Foundation
import Observation
#if DAYLIGHT_SESSION_DIAGNOSTICS
import DaylightDirect
#endif

/// The app's state, and the intents its screens send. Screens read the
/// state and call these methods; the rules live here and in the types it
/// builds, such as `MacsList`.
@MainActor
@Observable
final class AppModel {
    /// The device the app runs on, as the wording names it.
    let device: DeviceKind

    /// Whether Welcome is on screen, on the first launch only.
    private(set) var showsWelcome: Bool

    // MARK: Macs

    private(set) var nearby = Nearby()
    let lastScreens: LastScreens
    private(set) var pairs: [PairedMac] {
        didSet { lastScreens.synchronize(pairs) }
    }
    private(set) var account: AccountStatus
    private(set) var accountMacs: AccountMacs = .loading
    /// What an alert says about the account, until answered.
    private(set) var accountNotice: AccountNotice?
    private(set) var isSigningIn = false
    /// Where deleting the account has got to.
    private(set) var deletionStage: DeletionStage {
        didSet { updateNetworkWatch() }
    }
    /// Whether Delete Account is under way. Until it ends, Sign Out and
    /// Delete Account do nothing, and Settings dims them.
    var isDeletingAccount: Bool { deletionStage == .confirming || deletionStage == .deleting }

    /// What Macs shows.
    var macs: MacsList {
        MacsList(nearby: nearby, pairs: pairs, account: account, accountMacs: accountMacs)
    }

    // MARK: Settings

    /// How touches drive the pointer when a desktop opens.
    private(set) var pointerMode: PointerMode
    /// How touches drive the pointer on the open desktop: Settings' mode
    /// when it opened, until switched there.
    private(set) var desktopPointerMode: PointerMode
    /// Whether the Mac's sound plays (A13).
    private(set) var playsSound: Bool
    /// The picture settings of the paired Macs whose settings were changed.
    private var pictureSettingsByMac: [MacID: PictureSettings]

    // MARK: Pair and connect

    /// Where Pair is, while it is open.
    private(set) var pairingStep: PairingStep?
    private(set) var connection: ConnectionState = .idle {
        didSet {
            // Connecting and the desktop cover Macs.
            updateLooking()
            // The desktop has closed, or another is on its way.
            switch connection {
            case .idle, .connecting: desktop = nil
            case .connected, .ended: break
            }
        }
    }
    /// What the desktop shows of its Mac, from when it opens until it
    /// closes.
    private(set) var desktop: DesktopDisplay?
    /// Why the last connection failed or session ended, until dismissed.
    #if DAYLIGHT_SESSION_DIAGNOSTICS
    private(set) var alert: ConnectionAlert? {
        didSet {
            if let alert { trace.record(.alertQueued, alert: alert) }
            else if oldValue != nil { trace.record(.alertDismissed) }
        }
    }
    @ObservationIgnored var trace = ConnectionTrace()
    #else
    private(set) var alert: ConnectionAlert?
    #endif

    /// Why pairing didn't finish, over the PIN, or the first step when
    /// there was no PIN, until answered.
    var pairingAlert: PairingAlert? {
        switch pairingStep {
        case .failed(let request, let failure, _): PairingAlert(mac: request.mac, failure: failure, device: device)
        case .couldNotStart(let mac): PairingAlert(mac: mac, failure: .failed, device: device)
        default: nil
        }
    }

    /// That nothing answered at the address, over Enter Address until
    /// answered.
    var addressAlert: AddressAlert? {
        guard case .address(.noAnswer(let address)) = pairingStep else { return nil }
        return AddressAlert(address: address)
    }

    /// That signing in or deleting the account didn't work, or what became of
    /// the account, over whichever screen is open until answered.
    var accountAlert: AccountAlert? { accountNotice.map { AccountAlert(notice: $0, device: device) } }

    /// That a paired Mac couldn't be forgotten, over its settings until
    /// answered.
    private(set) var forgetAlert: ForgetAlert?

    /// The name Macs show for this device, such as "Device 1A2B3C4D".
    var nameOnMacs: String { pairing.nameOnMacs }

    private let discovery: any DiscoveryService
    private let pairing: any PairingService
    private let accountService: any AccountService
    private let connections: any ConnectionService
    private let preferences: any Preferences
    private let networkPaths: any NetworkPathMonitoring
    private let timing: Timing
    /// Where text copied on the Mac goes.
    private let clipboard: any ClipboardWriter

    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var isLooking = false
    @ObservationIgnored private var isWatchingAccount = false
    /// Whether the app has been in the background since the person confirmed
    /// the deletion that is under way.
    @ObservationIgnored private var leftWhileDeleting = false
    /// Whether a check came due while another check, or the deletion itself,
    /// was finding out.
    @ObservationIgnored private var checksDeletionAgain = false
    @ObservationIgnored private var isWatchingNetwork = false
    /// The network path as last reported, while it's watched.
    @ObservationIgnored private var networkPath: NetworkPath?
    @ObservationIgnored private var session: (any DesktopSession)? {
        didSet {
            if session == nil { lastScreens.finish(desktop?.lastScreen) }
            displays?.close()
            #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
            if trace.benchmark != nil {
                displays = nil
                sharing = nil
                return
            }
            #endif
            displays = SessionDisplays(session?.pictures)
            sharing = session.map { DesktopSharing(session: $0, clipboard: clipboard) }
        }
    }
    private(set) var displays: SessionDisplays?
    /// What the open desktop shares with its Mac, while one is open.
    private(set) var sharing: DesktopSharing?
    /// Counts connection attempts, so a late report from an earlier attempt
    /// changes nothing.
    @ObservationIgnored private var attempt = 0

    // The waits in progress, which tests wait for.
    @ObservationIgnored private(set) var searchTimer: Task<Void, Never>?
    @ObservationIgnored private(set) var lookupTask: Task<Void, Never>?
    @ObservationIgnored private(set) var pinTimer: Task<Void, Never>?
    @ObservationIgnored private(set) var pairingTask: Task<Void, Never>?
    @ObservationIgnored private(set) var connectTask: Task<Void, Never>?
    /// The check of an unconfirmed deletion. One runs at a time.
    @ObservationIgnored private(set) var deletionCheck: Task<Void, Never>?

    init(device: DeviceKind,
         discovery: any DiscoveryService,
         pairing: any PairingService,
         account: any AccountService,
         connections: any ConnectionService,
         preferences: any Preferences,
         clipboard: any ClipboardWriter,
         networkPaths: any NetworkPathMonitoring,
         timing: Timing = Timing(),
         lastScreens: LastScreens = LastScreens()) {
        self.lastScreens = lastScreens
        self.device = device
        self.discovery = discovery
        self.pairing = pairing
        self.accountService = account
        self.connections = connections
        self.preferences = preferences
        self.networkPaths = networkPaths
        self.timing = timing
        self.clipboard = clipboard
        pairs = pairing.pairedMacs
        self.account = account.isSignedIn ? .signedIn : .signedOut
        deletionStage = account.isSignedIn && account.hasUnconfirmedDeletion ? .unconfirmed : .idle
        showsWelcome = !preferences.hasSeenWelcome
        pointerMode = preferences.pointerMode
        desktopPointerMode = preferences.pointerMode
        playsSound = preferences.playsSound
        pictureSettingsByMac = preferences.pictureSettings
        lastScreens.synchronize(pairs)
    }

    // MARK: Lifecycle

    /// The app is active: past Welcome, look for Macs on this network, and
    /// on the account when signed in.
    func becameActive() {
        isActive = true
        guard !showsWelcome else { return }
        startWatching()
    }

    /// Continue on Welcome. Looking for Macs starts now, so iOS asks for
    /// Local Network access right after Welcome (A14).
    func finishWelcome() {
        guard showsWelcome else { return }
        preferences.hasSeenWelcome = true
        showsWelcome = false
        guard isActive else { return }
        startWatching()
    }

    private func startWatching() {
        updateLooking()
        updateNetworkWatch()
        checkDeletionIfDue()
        watchAccount()
    }

    /// The app moved to the background: stop looking, and end the desktop,
    /// which Macs then explains (A7).
    func movedToBackground() {
        isActive = false
        if deletionStage == .deleting { leftWhileDeleting = true }
        updateLooking()
        updateNetworkWatch()
        stopWatchingAccount()
        switch connection {
        case .idle:
            break
        case .connecting:
            cancelConnecting()
        case .connected(let mac):
            #if DAYLIGHT_SESSION_DIAGNOSTICS
            trace.record(.backgroundStop)
            #endif
            session?.disconnect()
            session = nil
            connection = .ended(mac)
            alert = ConnectionAlert(mac: mac, reason: .ended(.background), device: device)
        case .ended:
            break
        }
    }

    // MARK: Looking on this network

    /// Try Again on Nothing Found: looks again for the whole search time.
    func lookAgain() {
        guard showsMacs else { return }
        stopLooking()
        nearby.searchedLongEnough = false
        startLooking()
    }

    /// Whether Macs is on screen: active, past Welcome, and not replaced by
    /// Connecting or a desktop. Settings and Pair show over it, and leave
    /// it as it was.
    private var showsMacs: Bool {
        isActive && !showsWelcome && connection == .idle
    }

    /// The app looks for Macs only while Macs is on screen (section 4.1).
    private func updateLooking() {
        if showsMacs { startLooking() } else { stopLooking() }
    }

    private func startLooking() {
        guard showsMacs, !isLooking else { return }
        isLooking = true
        discovery.start { [weak self] update in self?.apply(update) }
        if !nearby.searchedLongEnough {
            searchTimer = after(timing.search) { $0.nearby.searchedLongEnough = true }
        }
    }

    private func stopLooking() {
        guard isLooking else { return }
        isLooking = false
        discovery.stop()
        searchTimer?.cancel()
        searchTimer = nil
    }

    private func apply(_ update: DiscoveryUpdate) {
        switch update {
        case .found(let macs):
            nearby.localNetworkDenied = false
            nearby.macs = macs
            nearby.unverified = discovery.unverified
            // A check that found a paired Mac saved its name as it is now.
            pairs = pairing.pairedMacs
        case .localNetworkDenied:
            nearby.localNetworkDenied = true
            nearby.macs = []
            nearby.unverified = []
        }
    }

    // MARK: Account

    /// Sign in with Apple, in Settings or under On Your Account.
    func signIn() async {
        guard !isSigningIn, account != .signedIn else { return }
        isSigningIn = true
        accountNotice = nil
        defer { isSigningIn = false }
        do {
            try await accountService.signIn()
        } catch {
            if error as? AccountError != .cancelled { accountNotice = .signInFailed }
            return
        }
        account = .signedIn
        accountMacs = .loading
        watchAccount()
    }

    /// Sign Out in Settings. Pairings stay, so Macs on this network still
    /// work. An unconfirmed deletion is forgotten. It does nothing while the
    /// account is being deleted.
    func signOut() async {
        guard account != .signedOut, !isDeletingAccount else { return }
        sessionEnded(as: .signedOut)
        accountNotice = nil
        await accountService.signOut()
    }

    /// Delete in the Delete Account confirmation. The account goes for every
    /// device; pairings stay on each until forgotten there. A second Delete
    /// while one runs does nothing. If an earlier deletion is unconfirmed,
    /// that is checked first, and Apple's sheet opens only if the account is
    /// still there.
    func deleteAccount() async {
        guard !isDeletingAccount else { return }
        switch account {
        case .signedIn:
            accountNotice = nil
        case .signedOut:
            return
        case .expired:
            // The session ended while Settings was still asking.
            accountNotice = .deleteNotSignedIn
            return
        }
        if deletionStage == .unconfirmed {
            deletionStage = .deleting
            await checkDeletion().value
            guard deletionStage == .confirming else { return }
        } else {
            deletionStage = .confirming
        }
        leftWhileDeleting = false
        checksDeletionAgain = false
        do {
            let found = try await accountService.deleteAccount { [weak self] in self?.deletionStage = .deleting }
            deletionEnded(found)
            // Whoever watched Settings saw it happen. Whoever left didn't.
            if found == .deleted, leftWhileDeleting { accountNotice = .accountDeleted }
        } catch {
            deletionStage = .idle
            switch error as? AccountError {
            case .cancelled:
                break
            case .differentAppleAccount:
                accountNotice = .deleteConfirmedWithDifferentAccount
            case .notSignedIn:
                sessionEnded(as: .expired)
                accountNotice = .deleteNotSignedIn
            case .failed, nil:
                accountNotice = .deleteFailed
            }
            watchAccountAgain()
        }
    }

    /// Shows what became of a deletion.
    private func deletionEnded(_ found: AccountDeletion) {
        switch found {
        case .deleted:
            sessionEnded(as: .signedOut)
        case .stillThere:
            deletionStage = .idle
            accountNotice = .accountStillThere
            watchAccountAgain()
        case .unconfirmed:
            deletionStage = .unconfirmed
            accountNotice = .deleteUnconfirmed
            stillUnconfirmed()
        case .sessionExpired:
            sessionEnded(as: .expired)
        }
    }

    /// The account session has ended, so there's no list of Macs to watch,
    /// and nothing left to delete with it.
    private func sessionEnded(as status: AccountStatus) {
        stopWatchingAccount()
        account = status
        accountMacs = .loading
        forgetDeletion()
    }

    // MARK: Checking an unconfirmed deletion

    /// The app became active, or its network may reach more than before:
    /// checks an unconfirmed deletion, or does so again once whatever is
    /// finding out about it has ended without an answer.
    private func checkDeletionIfDue() {
        guard isActive else { return }
        switch deletionStage {
        case .idle, .confirming: break
        case .unconfirmed where deletionCheck == nil: checkDeletion()
        case .unconfirmed, .deleting: checksDeletionAgain = true
        }
    }

    /// Finds out what became of an unconfirmed deletion. Joins the check
    /// that is running, if there is one.
    @discardableResult
    private func checkDeletion() -> Task<Void, Never> {
        if let deletionCheck { return deletionCheck }
        checksDeletionAgain = false
        let check = Task { [weak self, accountService] in
            let found = await accountService.checkDeletion()
            // The session it was about has ended, as by signing out.
            guard !Task.isCancelled else { return }
            self?.deletionCheck = nil
            self?.checkEnded(found)
        }
        deletionCheck = check
        return check
    }

    /// Shows what a check found. Nil if there was nothing to find out about.
    private func checkEnded(_ found: AccountDeletion?) {
        // Delete was tapped again, and waits for this.
        let isBeforeDeleting = deletionStage == .deleting
        guard let found, !(isBeforeDeleting && found == .stillThere) else {
            deletionStage = isBeforeDeleting ? .confirming : .idle
            watchAccountAgain()
            return
        }
        switch found {
        case .deleted:
            deletionEnded(.deleted)
            accountNotice = .accountDeleted
        case .unconfirmed where !isBeforeDeleting:
            // Settings says so already.
            stillUnconfirmed()
        case .stillThere, .unconfirmed, .sessionExpired:
            deletionEnded(found)
        }
    }

    /// Nobody could tell what became of the deletion.
    private func stillUnconfirmed() {
        if isActive, !isWatchingAccount {
            // The list said that the session has ended, which may be because
            // the account is gone or because the session expired.
            accountMacs = .unavailable(retrying: false)
        }
        if checksDeletionAgain { checkDeletionIfDue() }
    }

    /// The session that a deletion was about has ended, and the deletion is
    /// forgotten with it. Whatever a running check finds changes nothing.
    private func forgetDeletion() {
        deletionCheck?.cancel()
        deletionCheck = nil
        checksDeletionAgain = false
        deletionStage = .idle
    }

    /// Watches this device's network while it may help to find out what
    /// became of a deletion.
    private func updateNetworkWatch() {
        let watches = isActive && (deletionStage == .deleting || deletionStage == .unconfirmed)
        guard watches != isWatchingNetwork else { return }
        isWatchingNetwork = watches
        networkPath = nil
        if watches {
            networkPaths.start { [weak self] path in self?.networkChanged(to: path) }
        } else {
            networkPaths.stop()
        }
    }

    private func networkChanged(to path: NetworkPath) {
        let previous = networkPath
        networkPath = path
        if path.shouldCheckAgain(after: previous) { checkDeletionIfDue() }
    }

    // MARK: Macs on the account

    /// Try Again under On Your Account, when its list can't be loaded.
    func retryAccountMacs() {
        guard account == .signedIn, accountMacs == .unavailable(retrying: false) else { return }
        accountMacs = .unavailable(retrying: true)
        if isWatchingAccount {
            accountService.retryMacs()
        } else {
            watchAccount()
        }
    }

    /// OK on an alert about the account. Anything newer than it stays to be
    /// told.
    func dismissAccountAlert(_ alert: AccountAlert) {
        if alert == accountAlert { accountNotice = nil }
    }

    private func watchAccount() {
        guard isActive, account == .signedIn, !isWatchingAccount else { return }
        isWatchingAccount = true
        accountService.watchMacs { [weak self] update in self?.apply(update) }
    }

    /// Asks for the account's Macs again if the list ended while a deletion
    /// was to say why.
    private func watchAccountAgain() {
        guard isActive, account == .signedIn, !isWatchingAccount else { return }
        accountMacs = .loading
        watchAccount()
    }

    private func stopWatchingAccount() {
        guard isWatchingAccount else { return }
        isWatchingAccount = false
        accountService.stopWatchingMacs()
    }

    private func apply(_ update: AccountMacsUpdate) {
        guard account == .signedIn else { return }
        switch update {
        case .macs(let macs):
            accountMacs = .loaded(macs)
        case .unavailable:
            accountMacs = .unavailable(retrying: false)
        case .expired:
            // The session ends with its account, so while a deletion is under
            // way or unconfirmed, only its outcome says which this is.
            switch deletionStage {
            case .idle:
                sessionEnded(as: .expired)
            case .confirming, .deleting:
                stopWatchingAccount()
            case .unconfirmed:
                stopWatchingAccount()
                checkDeletion()
            }
        }
    }

    // MARK: Pairing

    /// Pair on the card of a Mac on this network.
    func startPairing(_ id: MacID) {
        guard pairingStep == nil, let mac = nearbyMac(id) else { return }
        pairingStep = .start(mac)
    }

    /// Pair Again on the row of a computer that says it's a paired Mac but
    /// couldn't prove it. Pairing goes to that computer, under the name this
    /// device knows the Mac by rather than the one the computer gives, and
    /// the current pairing stays until the new one is made.
    func pairAgain(_ id: MacID) {
        guard pairingStep == nil, let known = pairedMac(id),
              var mac = nearby.unverified.first(where: { $0.id == id })?.toPairAgain else { return }
        mac.name = known.name
        pairingStep = .start(mac)
    }

    /// Whether pairing with `mac` would replace a pairing this device has,
    /// which Pair's first step explains.
    func isPairingAgain(with mac: NearbyMac) -> Bool {
        pairs.contains { $0.id == mac.id }
    }

    /// Whether the account's list, as last loaded, has the Mac.
    func isOnAccount(_ id: MacID) -> Bool {
        accountMac(id) != nil
    }

    /// Enter Address… on Macs, for a Mac that isn't listed.
    func enterAddress() {
        guard pairingStep == nil else { return }
        pairingStep = .address(.editing)
    }

    /// Pair on Enter Address: asks what answers at `address`, then explains
    /// pairing with the Mac found there. If it's a paired Mac that proves
    /// it, Pair closes, and Macs lists it.
    func findMac(at address: String) {
        guard pairingStep == .address(.editing) else { return }
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return }
        lookUp(address)
    }

    /// OK on Nothing Found at an address: back to editing it.
    func dismissAddressAlert() {
        guard case .address(.noAnswer) = pairingStep else { return }
        pairingStep = .address(.editing)
    }

    /// Try Again on Nothing Found at an address: looks it up again.
    func retryAddress() {
        guard case .address(.noAnswer(let address)) = pairingStep else { return }
        lookUp(address)
    }

    private func lookUp(_ address: String) {
        pairingStep = .address(.lookingUp(address))
        lookupTask = Task { [weak self, discovery] in
            do {
                let mac = try await discovery.find(at: address)
                self?.lookupFinished(address, found: mac)
            } catch is CancellationError {
                return
            } catch is LocalNetworkDenied {
                guard self?.pairingStep == .address(.lookingUp(address)) else { return }
                self?.localNetworkDenied()
            } catch {
                self?.lookupFinished(address, found: nil)
            }
        }
    }

    /// Continue on Pair: shows the PIN and waits for the Mac's owner to
    /// enter it.
    func continuePairing() {
        guard case .start(let mac) = pairingStep else { return }
        requestPairing(with: mac)
    }

    /// Try Again when pairing didn't finish: starts over with a new PIN.
    func retryPairing() {
        switch pairingStep {
        case .failed(let request, _, _): requestPairing(with: request.mac)
        case .couldNotStart(let mac): requestPairing(with: mac)
        default: return
        }
    }

    /// Connect Now after pairing.
    func connectAfterPairing() {
        guard case .paired(let mac) = pairingStep else { return }
        pairingStep = nil
        connect(to: mac.id)
    }

    /// Done after pairing, OK when it didn't finish, or Cancel at any step:
    /// back to Macs, with no alert.
    func closePairing() {
        stopPairingWork()
        pairingStep = nil
    }

    /// Forget in a paired Mac's settings. This device's pairing and the
    /// Mac's picture settings go; the Mac keeps its record of this device
    /// until it is removed there. If the pairing can't be removed, both stay
    /// and an alert says so. Returns whether the Mac was forgotten.
    @discardableResult
    func forget(_ id: MacID) -> Bool {
        do {
            try pairing.forget(id)
        } catch {
            forgetAlert = pairedMac(id).map { ForgetAlert(mac: $0, device: device) }
            return false
        }
        pairs = pairing.pairedMacs
        if pictureSettingsByMac.removeValue(forKey: id) != nil {
            preferences.pictureSettings = pictureSettingsByMac
        }
        return true
    }

    /// OK on the alert that says a Mac couldn't be forgotten.
    func dismissForgetAlert() {
        forgetAlert = nil
    }

    private func lookupFinished(_ address: String, found mac: NearbyMac?) {
        guard pairingStep == .address(.lookingUp(address)) else { return }
        lookupTask = nil
        guard let mac else {
            pairingStep = .address(.noAnswer(address))
            return
        }
        if mac.isPaired && pairs.contains(where: { $0.id == mac.id }) {
            // Already paired, and listed on Macs from now on: there's
            // nothing new to show.
            closePairing()
        } else {
            pairingStep = .start(mac)
        }
    }

    private func requestPairing(with mac: NearbyMac) {
        stopPairingWork()
        let request: PairingRequest
        do {
            request = try pairing.begin(with: mac)
        } catch {
            pairingStep = .couldNotStart(mac)
            return
        }
        pairingStep = .pin(request)
        pairingTask = Task { [weak self, pairing] in
            do {
                _ = try await pairing.pair(request)
                self?.pairingFinished(request, failure: nil)
            } catch is CancellationError {
                return
            } catch is LocalNetworkDenied {
                guard self?.pairingStep == .pin(request) else { return }
                self?.localNetworkDenied()
            } catch {
                self?.pairingFinished(request, failure: error as? PairingFailure ?? .notAnswering)
            }
        }
        // The service says when the request expires. This only ends one it
        // never answers.
        let left = max(request.expires.timeIntervalSince(timing.now()), 0)
        pinTimer = after(.seconds(left) + timing.pinBackstop) { $0.pairingFinished(request, failure: .expired) }
    }

    /// Ends the PIN step: paired, or why not.
    private func pairingFinished(_ request: PairingRequest, failure: PairingFailure?) {
        guard pairingStep == .pin(request) else { return }
        stopPairingWork()
        if let failure {
            pairingStep = .failed(request, failure, at: timing.now())
        } else {
            pairs = pairing.pairedMacs
            lastScreens.clear(request.mac.id)
            // Pairing proved the Mac over the pinned connection, as
            // discovery reports it from now on.
            if let index = nearby.macs.firstIndex(where: { $0.id == request.mac.id }) {
                nearby.macs[index].isPaired = true
            } else if nearby.unverified.contains(where: { $0.id == request.mac.id }) {
                var proved = request.mac
                proved.isPaired = true
                nearby.macs.append(proved)
            }
            nearby.unverified.removeAll { $0.id == request.mac.id }
            pairingStep = .paired(request.mac)
        }
    }

    /// Local Network access was denied while pairing or looking up an
    /// address: Pair closes, and Macs explains it instead of an alert.
    private func localNetworkDenied() {
        closePairing()
        apply(DiscoveryUpdate.localNetworkDenied)
    }

    private func stopPairingWork() {
        lookupTask?.cancel()
        pairingTask?.cancel()
        pinTimer?.cancel()
        lookupTask = nil
        pairingTask = nil
        pinTimer = nil
    }

    // MARK: Settings

    /// The paired Macs, as Settings lists them: those on this network
    /// first, as on Macs, then the rest, each by name. Those on this network
    /// carry their host name.
    var pairedMacs: [MacSummary] {
        pairs.compactMap { summary(of: $0.id) }
            .sorted { first, second in
                let firstIsHere = pairedNearbyMac(first.id) != nil
                let secondIsHere = pairedNearbyMac(second.id) != nil
                return firstIsHere != secondIsHere
                    ? firstIsHere
                    : MacsList.precedes((first.name, first.id), (second.name, second.id))
            }
    }

    /// A paired Mac, as its settings show it, or nil if it isn't paired.
    func pairedMac(_ id: MacID) -> MacSummary? {
        pairs.contains { $0.id == id } ? summary(of: id) : nil
    }

    /// A paired Mac's picture settings: those chosen for it, or the
    /// defaults.
    func pictureSettings(for id: MacID) -> PictureSettings {
        pictureSettingsByMac[id] ?? PictureSettings()
    }

    /// Resolution in a paired Mac's settings.
    func setResolution(_ resolution: Resolution, for id: MacID) {
        changePictureSettings(of: id) { $0.resolution = resolution }
    }

    /// Bitrate in a paired Mac's settings. A manual bitrate outside 5–150
    /// Mbps isn't saved, as in the Mac app.
    func setBitrate(_ bitrate: Bitrate, for id: MacID) {
        guard bitrate.isValid else { return }
        changePictureSettings(of: id) { $0.bitrate = bitrate }
    }

    /// Typing a paired Mac's Mbps has ended: on leaving the field, the
    /// Mac's page or Settings. Saves what was typed if it's whole Mbps from
    /// 5 to 150. Otherwise the field goes back to the bitrate saved before
    /// typing began. Typing itself saves nothing.
    func finishTypingBitrate(_ draft: inout BitrateDraft, for id: MacID) {
        let saved = pictureSettings(for: id).bitrate
        // Automatic was chosen while typing.
        guard saved != .automatic else { return }
        if let bitrate = draft.finishTyping(saved: saved) {
            setBitrate(bitrate, for: id)
        }
    }

    /// Pointer in Settings: the mode a desktop opens in.
    func setPointerMode(_ mode: PointerMode) {
        pointerMode = mode
        preferences.pointerMode = mode
    }

    /// Pointer mode in the desktop's toolbar or Touch Controls: for this
    /// desktop only.
    func switchDesktopPointerMode(to mode: PointerMode) {
        desktopPointerMode = mode
    }

    /// Sound in Settings.
    func setPlaysSound(_ plays: Bool) {
        playsSound = plays
        preferences.playsSound = plays
    }

    private func changePictureSettings(of id: MacID, _ change: (inout PictureSettings) -> Void) {
        guard pairs.contains(where: { $0.id == id }) else { return }
        var settings = pictureSettings(for: id)
        change(&settings)
        pictureSettingsByMac[id] = settings
        preferences.pictureSettings = pictureSettingsByMac
    }

    // MARK: Connecting

    /// Connect on a paired Mac's card. A Mac on this network connects
    /// locally, even when it is on the account too (A15); otherwise an
    /// online Mac on the account connects over the internet.
    func connect(to id: MacID) {
        guard connection == .idle, pairs.contains(where: { $0.id == id }), let mac = summary(of: id) else { return }
        alert = nil
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        let trace = self.trace
        let traceID = trace.begin()
        #endif
        guard let route = route(to: id) else {
            let failure: ConnectionFailure = accountMac(id) == nil ? .notFound : .notOnline
            alert = ConnectionAlert(mac: mac, reason: .failed(failure), device: device)
            return
        }
        attempt += 1
        let current = attempt
        #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
        let picture = trace.benchmark == nil ? pictureSettings(for: id) : DeviceBenchmark.picture
        #else
        let picture = pictureSettings(for: id)
        #endif
        desktopPointerMode = pointerMode
        connection = .connecting(mac)
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        trace.dialing(route)
        #if DAYLIGHT_REFERENCE_STREAM
        if trace.benchmark != nil && mac.kind != .mac {
            connectionFailed(mac, .incompatible, attempt: current)
            return
        }
        #endif
        #endif
        connectTask = Task { [weak self, connections] in
            do {
                #if DAYLIGHT_SESSION_DIAGNOSTICS
                let session = try await trace.duringAttempt(traceID) {
                    try await connections.connect(route, picture: picture) { [weak self] end in
                        let currentSession = self?.attempt == current && self?.connection == .connected(mac)
                        trace.record(currentSession ? .sessionEnded : .lateEnding, for: traceID)
                        self?.sessionEnded(end, attempt: current)
                    }
                }
                #else
                let session = try await connections.connect(route, picture: picture) { [weak self] end in
                    self?.sessionEnded(end, attempt: current)
                }
                #endif
                guard let self, attempt == current, connection == .connecting(mac) else {
                    #if DAYLIGHT_SESSION_DIAGNOSTICS
                    trace.record(.lateConnection, for: traceID)
                    #endif
                    session.disconnect()
                    return
                }
                #if DAYLIGHT_SESSION_DIAGNOSTICS
                trace.record(.connected, for: traceID)
                #endif
                self.session = session
                connection = .connected(mac)
                var display = DesktopDisplay(session)
                #if !DAYLIGHT_REFERENCE_STREAM
                if display.pictures != nil { display.lastScreen = lastScreens.begin(mac.id) }
                #endif
                desktop = display
                connectTask = nil
            } catch is CancellationError {
                return
            } catch is LocalNetworkDenied {
                self?.localNetworkDenied(connectingTo: mac, attempt: current)
            } catch {
                self?.connectionFailed(mac, error as? ConnectionFailure ?? .noPath, attempt: current)
            }
        }
    }

    /// Cancel on Connecting.
    func cancelConnecting() {
        guard case .connecting = connection else { return }
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        trace.record(.cancelConnecting)
        #endif
        connectTask?.cancel()
        connectTask = nil
        connection = .idle
    }

    /// Sends what the keyboard typed or pressed to the open desktop's Mac.
    func send(_ input: KeyboardInput) {
        #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
        guard trace.benchmark == nil else { return }
        #endif
        guard case .connected = connection, displays?.switching == nil else { return }
        session?.send(input)
    }

    /// Sends what touches, or a trackpad or mouse joined to this device, ask
    /// of the open desktop's pointer.
    func send(_ input: PointerInput) {
        #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
        guard trace.benchmark == nil else { return }
        #endif
        guard case .connected = connection, displays?.switching == nil else { return }
        session?.send(input)
    }

    /// Disconnect in the desktop's toolbar.
    func disconnect() {
        guard case .connected = connection else { return }
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        trace.record(.toolbarStop)
        #endif
        closeDesktop()
    }

    #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
    func benchmarkExpired() {
        guard case .connected = connection, trace.benchmark != nil else { return }
        trace.record(.benchmarkStop)
        closeDesktop()
    }
    #endif

    private func closeDesktop() {
        session?.disconnect()
        session = nil
        connection = .idle
    }

    /// Try Again or Reconnect in a connection alert.
    func retryAfterAlert() {
        guard let alert, alert.retry != nil else { return }
        dismissAlert()
        connect(to: alert.mac.id)
    }

    /// OK in a connection alert. After a session ended, Macs comes back.
    func dismissAlert() {
        alert = nil
        if case .ended = connection { connection = .idle }
    }

    private func connectionFailed(_ mac: MacSummary, _ failure: ConnectionFailure, attempt current: Int) {
        guard attempt == current, connection == .connecting(mac) else { return }
        connectTask = nil
        connection = .idle
        if failure == .notPaired || failure == .blocked { lastScreens.clear(mac.id) }
        alert = ConnectionAlert(mac: mac, reason: .failed(failure), device: device)
    }

    /// Local Network access was denied while connecting: Connecting closes
    /// with no alert, and Macs explains it, as it does for pairing.
    private func localNetworkDenied(connectingTo mac: MacSummary, attempt current: Int) {
        guard attempt == current, connection == .connecting(mac) else { return }
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        trace.record(.localNetworkDenied)
        #endif
        connectTask = nil
        connection = .idle
        apply(DiscoveryUpdate.localNetworkDenied)
    }

    private func sessionEnded(_ end: SessionEnd, attempt current: Int) {
        guard attempt == current, case .connected(let mac) = connection else { return }
        if end == .revoked { lastScreens.clear(mac.id) }
        session = nil
        connection = .ended(mac)
        alert = ConnectionAlert(mac: mac, reason: .ended(end), device: device)
    }

    // MARK: Finding a Mac

    /// A Mac on this network, whether or not it proved it's paired.
    private func nearbyMac(_ id: MacID) -> NearbyMac? {
        nearby.localNetworkDenied ? nil : nearby.macs.first { $0.id == id }
    }

    /// A paired Mac on this network that proved it's that Mac.
    private func pairedNearbyMac(_ id: MacID) -> NearbyMac? {
        guard let mac = nearbyMac(id), mac.isPaired, pairs.contains(where: { $0.id == id }) else { return nil }
        return mac
    }

    /// The Mac on the account. A pairing with Sunshine is for this network
    /// alone, whatever the account lists with its ID.
    private func accountMac(_ id: MacID) -> AccountMac? {
        guard account == .signedIn, case .loaded(let macs) = accountMacs,
              !pairs.contains(where: { $0.id == id && $0.kind == .sunshine }) else { return nil }
        return macs.first { $0.id == id }
    }

    private func route(to id: MacID) -> ConnectionRoute? {
        if let mac = pairedNearbyMac(id) { return .local(mac) }
        if let mac = accountMac(id), mac.isOnline { return .internet(mac) }
        return nil
    }

    private func summary(of id: MacID) -> MacSummary? {
        if let mac = pairedNearbyMac(id) {
            return MacSummary(id: id, name: mac.name, hostName: mac.hostName, kind: mac.kind)
        }
        if let mac = accountMac(id) { return MacSummary(id: id, name: mac.name) }
        if let mac = pairs.first(where: { $0.id == id }) { return MacSummary(id: id, name: mac.name, kind: mac.kind) }
        return nil
    }

    /// Runs `action` after `duration`, unless cancelled first.
    private func after(_ duration: Duration, _ action: @escaping @MainActor (AppModel) -> Void) -> Task<Void, Never> {
        Task { [weak self, timing] in
            do { try await timing.sleep(duration) } catch { return }
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }
}
