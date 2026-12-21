import DaylightIdentity
import DaylightPairing
import Foundation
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

    /// Until the kit's connection replaces its stand-in, a paired Mac that
    /// was found doesn't open anything that looks like its desktop.
    @Test func openingAPairedMacAsksForAnUpdateAndShowsNoDesktop() async throws {
        let storage = StandInRecordStorage()
        let studio = try pairStudio(on: storage)
        let device = try ThisDevice(storage)
        await device.checks.answer(at: "studio.local", with: LiveDiscovery.studio)
        device.model.becameActive()
        await device.discovery.round?.value
        let found = MacSummary(id: studio.id, name: "Studio Mac", hostName: "studio.local")
        #expect(device.model.pairedMac(studio.id) == found)

        device.model.connect(to: studio.id)
        await device.model.connectTask?.value
        #expect(device.model.connection == .idle)
        #expect(device.model.sharing == nil)
        let alert = try #require(device.model.alert)
        #expect(alert == ConnectionAlert(mac: found, reason: .failed(.incompatible), device: .current))
        #expect(alert.retry == nil)
    }

    /// Until the kit's account replaces its stand-in, signing in shows no
    /// account.
    @Test func signingInFailsAndShowsNoAccount() async throws {
        let model = try ThisDevice(StandInRecordStorage()).model
        model.becameActive()
        await model.signIn()
        #expect(model.account == .signedOut)
        #expect(model.macs.account == .hidden)
        #expect(model.accountAlert == AccountAlert(problem: .signInFailed))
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
        #expect(locked.record == nil && locked.writes == 0)

        keychain.storage = storage
        start.start()
        let model = try #require(start.model)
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
        #expect(storage.record == damaged && storage.writes == 0)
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
    let discovery: LiveDiscoveryService
    let model: AppModel

    init(_ storage: StandInRecordStorage) throws {
        let store = try DeviceIdentityStore(storage: storage)
        discovery = LiveDiscoveryService(checks: checks, store: store, browser: StandInBrowser(),
                                         paths: StandInPaths())
        model = AppModel(store: store, discovery: discovery, preferences: FakePreferences())
    }
}
