import DaylightIdentity
import DaylightPairing
import Foundation
import Network
import Security
import Testing
@testable import Daylight

/// How the app starts: on this device's network and pairings, or on
/// stand-ins. Here "this device" is a stand-in too: nothing reaches a real
/// Mac, network or Keychain.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AppStartTests {
    // MARK: What the app runs on

    /// The app these tests run inside was launched on stand-ins.
    @Test func runsOnStandInsWhileItHostsTheTests() {
        #expect(AppStart.Source.launch == .scenario(.demo))
    }

    @Test func runsOnThisDeviceUnlessToldOtherwise() {
        #expect(AppStart.Source(scenario: nil, environment: [:]) == .device)
        #expect(AppStart.Source(scenario: nil, environment: ["XCODE_RUNNING_FOR_PREVIEWS": "0"]) == .device)
    }

    @Test func runsOnStandInsForAScenarioTheTestsOrAPreview() {
        #expect(AppStart.Source(scenario: "away", environment: [:]) == .scenario(.away))
        // A name that isn't a scenario never starts the app on this device.
        #expect(AppStart.Source(scenario: "awya", environment: [:]) == .scenario(.demo))
        #expect(AppStart.Source(scenario: nil, environment: ["XCTestConfigurationFilePath": "/tests"])
            == .scenario(.demo))
        #expect(AppStart.Source(scenario: nil, environment: ["XCODE_RUNNING_FOR_PREVIEWS": "1"]) == .scenario(.demo))
    }

    // MARK: Starting on this device

    @Test func startsANewDeviceSignedOutWithNoMacs() throws {
        let storage = StandInRecordStorage()
        let model = try ThisDevice(storage).model
        #expect(storage.writes == 1)
        #expect(model.pairs.isEmpty)
        #expect(model.account == .signedOut)
        #expect(model.macs.isLookingOnly)
        #expect(model.nameOnMacs == (try DeviceIdentityStore(storage: storage)).identity.nameOnMac)
    }

    @Test func startsWithThePairingsThisDeviceKeeps() throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let model = try ThisDevice(storage).model
        #expect(model.pairs == [studio])
        #expect(model.pairedMacs == [MacSummary(id: studio.id, name: "Studio Mac")])
    }

    /// The app needs no account to open a paired Mac's desktop. It asks at
    /// the address where the Mac proved itself to discovery's check, and for
    /// the picture chosen for that Mac.
    @Test func opensAPairedMacsDesktopWhereItProvedItself() async throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let device = try ThisDevice(storage)
        var answering = LiveDiscovery.studio
        answering.lastIPv4 = "192.168.1.20"
        await device.checks.answer(at: "studio.local", with: answering)
        device.model.becameActive()
        await device.discovery.round?.value
        let found = MacSummary(id: studio.id, name: "Studio Mac", hostName: "studio.local")
        #expect(device.model.pairedMac(studio.id) == found)
        #expect(device.model.account == .signedOut)

        device.model.setResolution(.qhd, for: studio.id)
        device.model.connect(to: studio.id)
        await device.model.connectTask?.value
        #expect(device.model.connection == .connected(found) && device.model.alert == nil)
        let call = try #require(device.dialer.calls.first)
        #expect(device.dialer.calls.count == 1 && call.host.hostID == LiveDiscovery.studio.id)
        #expect(call.address == IPv4Address("192.168.1.20"))
        #expect(call.request.width == 2560 && call.request.height == 1440)
        #expect(call.request.audio)

        // What the keyboard types goes to that desktop, and Disconnect ends
        // it.
        device.model.send(.text("a"))
        #expect(device.dialer.desktops.map(\.sent.count) == [1])
        device.model.disconnect()
        #expect(device.dialer.desktops.map(\.stops) == [1] && device.model.connection == .idle)

        // Sound can change between connections without relaunching the app.
        device.model.setPlaysSound(false)
        device.model.connect(to: studio.id)
        await device.model.connectTask?.value
        #expect(device.dialer.calls.map { $0.request.audio } == [true, false])
        device.model.disconnect()
    }

    /// What the Mac says when it declines is what the alert says. Nothing
    /// asks for an update of Daylight unless the Mac did.
    @Test func tellsWhyAPairedMacDeclined() async throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let device = try ThisDevice(storage)
        var answering = LiveDiscovery.studio
        answering.lastIPv4 = "192.168.1.20"
        await device.checks.answer(at: "studio.local", with: answering)
        device.model.becameActive()
        await device.discovery.round?.value
        let found = MacSummary(id: studio.id, name: "Studio Mac", hostName: "studio.local")

        device.dialer.answer = .fail(.launch(.refused(.busy)))
        device.model.connect(to: studio.id)
        await device.model.connectTask?.value
        #expect(device.model.connection == .idle && device.model.sharing == nil)
        #expect(device.model.alert == ConnectionAlert(mac: found, reason: .failed(.busy), device: .current))
    }

    /// The kit says that iOS denied Local Network access. Macs explains
    /// that, in place of an alert about the Mac.
    @Test func showsLocalNetworkIsOffWhenAConnectionIsDeniedIt() async throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let device = try ThisDevice(storage)
        var answering = LiveDiscovery.studio
        answering.lastIPv4 = "192.168.1.20"
        await device.checks.answer(at: "studio.local", with: answering)
        device.model.becameActive()
        await device.discovery.round?.value

        device.dialer.answer = .fail(.connection(.localNetworkDenied))
        device.model.connect(to: studio.id)
        await device.model.connectTask?.value
        #expect(device.model.connection == .idle && device.model.alert == nil)
        #expect(device.model.macs.network == .localNetworkOff)
    }

    /// A computer that Bonjour finds claims to be Studio Mac, under a name
    /// of its own, but can't prove it.
    @Test func offersToPairAgainWithAComputerThatCannotProveItIsAPairedMac() async throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let device = try ThisDevice(storage)
        await device.checks.answer(at: "other.local", with: .init(id: LiveDiscovery.studio.id, name: "Another Name",
                                                                  proves: false))
        device.model.becameActive()
        await device.discovery.round?.value
        device.browser.find(LiveDiscovery.studioService, at: "other.local.")
        while device.model.nearby.unverified.isEmpty {
            try Task.checkCancellation()
            await Task.yield()
        }
        #expect(device.model.macs.network == .macs([MacCard(id: studio.id, name: "Studio Mac",
                                                            status: .notVerified(isOnlineOnAccount: false))]))
        #expect(device.model.macs.otherPaired.isEmpty)

        device.model.pairAgain(studio.id)
        let step = PairingStep.start(NearbyMac(id: studio.id, name: "Studio Mac", hostName: "other.local"))
        #expect(device.model.pairingStep == step)
        #expect(device.model.pairs == [studio])
    }

    /// Until the kit's account replaces its stand-in, signing in shows no
    /// account.
    @Test func signingInFailsAndShowsNoAccount() async throws {
        let model = try ThisDevice(StandInRecordStorage()).model
        model.becameActive()
        await model.signIn()
        #expect(model.account == .signedOut)
        #expect(model.macs.account == .hidden)
        #expect(model.accountAlert == AccountAlert(notice: .signInFailed, device: .current))
    }

    // MARK: When the record can't be read

    @Test func startsOnceTheRecordCanBeRead() throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let record = storage.record
        let locked = StandInRecordStorage()
        locked.refuse(.read, with: errSecInteractionNotAllowed)
        let keychain = StandInKeychain(locked)
        let start = AppStart { try ThisDevice(keychain.storage).model }

        start.start()
        #expect(start.model == nil)
        #expect(start.problem != nil)
        #expect(locked.record == nil && locked.writes == 0)

        keychain.storage = storage
        start.start()
        let model = try #require(start.model)
        #expect(start.problem == nil)
        #expect(model.pairs == [studio])
        #expect(storage.record == record)

        // Once started, it goes on with the same model.
        start.start()
        #expect(start.model === model)
    }

    @Test func leavesADamagedRecordAsItIs() {
        let storage = StandInRecordStorage()
        let damaged = Data("damaged".utf8)
        storage.record = damaged
        let start = AppStart { try ThisDevice(storage).model }
        start.start()
        start.start()
        #expect(start.model == nil)
        #expect(start.problem == .damaged)
        #expect(storage.record == damaged && storage.writes == 0)
    }

    /// A new device has no pairings for the Keychain to have left alone, so
    /// it isn't told that they haven't been changed.
    @Test func saysItCouldNotSetUpWhenTheFirstRecordIsNotKept() {
        let storage = StandInRecordStorage()
        storage.refuse(.create, with: errSecNotAvailable)
        let start = device(on: storage)
        start.start()
        #expect(start.model == nil && start.problem == .cannotMakeKey)

        // Unless it only needs unlocking.
        storage.refuse(.create, with: errSecInteractionNotAllowed)
        start.start()
        #expect(start.model == nil && start.problem == .notUnlocked)
        #expect(storage.record == nil)
    }

    /// Each failure to start has its own screen, which needs its own cause.
    @Test func saysWhyItCannotStart() {
        #expect(StartProblem(DeviceIdentityError.notUnlocked) == .notUnlocked)
        #expect(StartProblem(DeviceIdentityError.keychain(errSecNotAvailable)) == .refused)
        #expect(StartProblem(DeviceIdentityError.invalidRecord) == .damaged)
        #expect(StartProblem(DeviceIdentityError.cannotMakeIdentity) == .cannotMakeKey)
        #expect(StartProblem(DeviceIdentityError.cannotKeepIdentity(errSecNotAvailable)) == .cannotMakeKey)
        #expect(StartProblem(CancellationError()) == .refused)
    }

    // MARK: Starting again

    @Test func startsAgainWithNoMacsOnceTheDamagedRecordIsRemoved() throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let oldName = try DeviceIdentityStore(storage: storage).identity.nameOnMac
        let damaged = Data("damaged".utf8)
        storage.record = damaged
        let start = device(on: storage)
        start.start()

        // Asked first, and Cancel changes nothing.
        start.askToStartAgain()
        #expect(start.startAgainStep == .asks)
        start.dismissStartAgain()
        #expect(start.startAgainStep == nil)
        #expect(start.model == nil && storage.record == damaged)

        start.askToStartAgain()
        start.startAgain()
        let model = try #require(start.model)
        #expect(start.problem == nil && start.startAgainStep == nil)
        #expect(model.pairs.isEmpty && !model.pairs.contains(studio))
        #expect(model.nameOnMacs != oldName)
        #expect(storage.record != damaged)
    }

    @Test func saysWhenStartingAgainDidNotWorkAndCanTryAgain() throws {
        let storage = StandInRecordStorage()
        let damaged = Data("damaged".utf8)
        storage.record = damaged
        let removal = StandInRefusal(DeviceIdentityError.keychain(errSecNotAvailable))
        let start = AppStart(makeModel: { try ThisDevice(storage).model }, removeDamagedRecord: {
            if let error = removal.error { throw error }
            try DeviceIdentityStore.removeDamagedRecord(from: storage)
        })
        start.start()
        start.askToStartAgain()
        start.startAgain()
        #expect(start.startAgainStep == .failed)
        #expect(start.problem == .damaged && start.model == nil)
        #expect(storage.record == damaged)

        // Try Again, which fails again, then OK.
        start.startAgain()
        #expect(start.startAgainStep == .failed)
        start.dismissStartAgain()
        #expect(start.startAgainStep == nil && start.problem == .damaged)

        removal.error = nil
        start.askToStartAgain()
        start.startAgain()
        #expect(start.model != nil && start.startAgainStep == nil)
    }

    /// A record that can be read after all is kept, and the app starts with
    /// it.
    @Test func keepsARecordThatCanBeReadAfterAll() throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let record = storage.record
        storage.record = Data("damaged".utf8)
        let start = device(on: storage)
        start.start()
        start.askToStartAgain()

        storage.record = record
        start.startAgain()
        #expect(start.model?.pairs == [studio])
        #expect(storage.record == record)
    }

    @Test(arguments: [StartProblem.notUnlocked, .refused, .cannotMakeKey])
    func startsAgainOnlyFromADamagedRecord(_ problem: StartProblem) {
        var removed = false
        let failing = AppStart.failing(problem)
        failing.askToStartAgain()
        #expect(failing.problem == problem && failing.startAgainStep == nil)

        let start = AppStart(makeModel: { throw DeviceIdentityError.notUnlocked }, removeDamagedRecord: { removed = true })
        start.start()
        start.startAgain()
        #expect(!removed && start.startAgainStep == nil)
    }

    /// The question goes once the reason for it has, as when the app comes
    /// back to the front.
    @Test func stopsAskingOnceTheRecordIsNoLongerDamaged() {
        let refusal = StandInRefusal(.invalidRecord)
        let start = AppStart(makeModel: {
            if let error = refusal.error { throw error }
            return Scenario.paired.makeModel()
        })
        start.start()
        start.askToStartAgain()
        start.start()
        #expect(start.startAgainStep == .asks)

        refusal.error = .notUnlocked
        start.start()
        #expect(start.problem == .notUnlocked && start.startAgainStep == nil)

        refusal.error = .invalidRecord
        start.start()
        start.askToStartAgain()
        refusal.error = nil
        start.start()
        #expect(start.model != nil && start.problem == nil && start.startAgainStep == nil)
    }

    // MARK: What it says

    @Test func saysWhatToDoOnEachDevice() {
        let iPhone = StartProblem.allCases.map { StartMessage(problem: $0, device: .iPhone) }
        #expect(iPhone.map(\.title) == ["Unlock This iPhone", "Couldn’t Read Your Paired Macs",
                                        "Your Paired Macs Can’t Be Read", "Couldn’t Set Up Daylight"])
        #expect(iPhone.map(\.paragraphs) == [
            ["This iPhone hasn’t been unlocked since it restarted, so Daylight can’t read its paired Macs yet. Unlock it, then open Daylight again."],
            ["Your pairings haven’t been changed. Try again, or restart this iPhone if it keeps happening."],
            ["This iPhone’s record of its paired Macs is damaged. Daylight hasn’t changed it.",
             "To use Daylight, start again with no paired Macs. You’ll need to pair every Mac with this iPhone again."],
            ["This iPhone couldn’t make the key it pairs with. Try again, or restart this iPhone if it keeps happening."],
        ])
        for problem in StartProblem.allCases {
            let iPad = StartMessage(problem: problem, device: .iPad)
            #expect(!(iPad.paragraphs + [iPad.title]).joined().contains("iPhone"))
        }
    }

    @Test func saysWhatStartingAgainDoes() {
        let asks = StartAgainAlert(step: .asks, device: .iPhone)
        #expect(asks.title == "Start again with no paired Macs?")
        #expect(asks.message == "This permanently removes this iPhone’s pairings. You’ll need to pair every Mac again, "
            + "and each will show this iPhone under a new name. You can remove the old one in Paired Devices on the Mac.")
        let failed = StartAgainAlert(step: .failed, device: .iPhone)
        #expect(failed.title == "Couldn’t start again")
        #expect(failed.message == "This iPhone’s record of its paired Macs couldn’t be removed, so nothing has changed. "
            + "Try again, or restart this iPhone if it keeps happening.")
    }

    /// The app as it starts on the device that keeps its record in
    /// `storage`.
    private func device(on storage: StandInRecordStorage) -> AppStart {
        AppStart(makeModel: { try ThisDevice(storage).model },
                 removeDamagedRecord: { try DeviceIdentityStore.removeDamagedRecord(from: storage) })
    }

    /// Pairs the device that keeps its record in `storage` with Studio Mac,
    /// at studio.local.
    private func pairStudio(on storage: StandInRecordStorage) throws -> PairedMac {
        let store = try DeviceIdentityStore(storage: storage)
        let certificate = Data("Studio Mac".utf8)
        let pairID = PairID.derive(hostCertificate: certificate, clientCertificate: store.identity.certificate)
        try store.save(PairedHost(certificate: certificate, pairID: pairID, hostID: LiveDiscovery.studio.id,
                                  name: "Studio Mac", address: HostAddress(host: "studio.local")))
        return PairedMac(id: MacID(host: LiveDiscovery.studio.id), name: "Studio Mac")
    }
}

/// What a stand-in fails with, until a test says it works.
@MainActor
private final class StandInRefusal {
    var error: DeviceIdentityError?

    init(_ error: DeviceIdentityError) {
        self.error = error
    }
}

/// A Keychain that's locked, then unlocked, as a test says.
@MainActor
private final class StandInKeychain {
    var storage: StandInRecordStorage

    init(_ storage: StandInRecordStorage) {
        self.storage = storage
    }
}

/// The app as it starts on a device, with stand-ins for the device's
/// Keychain, Bonjour, the network and the Macs on it.
@MainActor
private struct ThisDevice {
    let checks = StandInChecks()
    let browser = StandInBrowser()
    /// Opens desktops in place of the kit, so that nothing is connected to.
    let dialer = StandInDialer()
    /// Opens those of computers running Sunshine.
    let sunshine = FakeConnectionService()
    let discovery: LiveDiscoveryService
    let model: AppModel

    init(_ storage: StandInRecordStorage) throws {
        let macs = try DeviceIdentityStore(storage: storage)
        let store = DevicePairings(macs: macs, sunshine: try SunshineStore(storage: StandInRecordStorage()))
        discovery = LiveDiscoveryService(checks: checks, store: store, browser: browser,
                                         paths: StandInPaths())
        model = AppModel(identity: macs.identity, store: store, discovery: discovery, preferences: FakePreferences(),
                         networkPaths: FakeNetworkPaths(), dialer: dialer,
                         sound: DesktopSound(output: StandInOutput(), center: NotificationCenter()), sunshine: sunshine)
    }
}
