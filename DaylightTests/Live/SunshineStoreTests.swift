import DaylightPairing
import Foundation
import GameStream
import Security
import Testing
@testable import Daylight

/// The pairings with computers running Sunshine, kept apart from this
/// device's identity, and together with the Macs' as the app uses them.
@MainActor
struct SunshineStoreTests {
    private let storage = StandInRecordStorage()
    private let linux = PairedComputer.linux
    private let games = PairedComputer.games

    // MARK: The record

    @Test func keepsPairingsForTheNextStart() throws {
        let store = try SunshineStore(storage: storage)
        #expect(store.computers.isEmpty && storage.record == nil)
        try store.save(linux)
        try store.save(games)
        #expect(store.computers == [linux, games])
        #expect(try SunshineStore(storage: storage).computers == [linux, games])
    }

    @Test func keepsOnePairingPerComputerAndWritesOnlyChanges() throws {
        let store = try SunshineStore(storage: storage)
        try store.save(linux)
        try store.save(games)
        let again = PairedComputer.computer(linux.id, named: "Linux PC", at: "192.168.1.30", pairing: 9)
        try store.save(again)
        #expect(store.computers == [again, games])
        let writes = storage.writes
        try store.save(again)
        #expect(storage.writes == writes)
    }

    @Test func forgetsOnlyThePairingItIsAskedTo() throws {
        let store = try SunshineStore(storage: storage)
        try store.save(linux)
        try store.save(games)
        try store.remove(linux.id)
        #expect(try SunshineStore(storage: storage).computers == [games])
        let writes = storage.writes
        try store.remove(linux.id)
        #expect(storage.writes == writes)
    }

    @Test func keepsThePairingsAsTheyWereWhenTheKeychainRefuses() throws {
        let store = try SunshineStore(storage: storage)
        try store.save(linux)
        storage.refuse(.replace, with: errSecNotAvailable)
        #expect(throws: DeviceIdentityError.keychain(errSecNotAvailable)) { try store.save(games) }
        #expect(throws: DeviceIdentityError.keychain(errSecNotAvailable)) { try store.remove(linux.id) }
        #expect(store.computers == [linux])
    }

    @Test(arguments: [Data("Not a record".utf8), Data()])
    func startsWithoutPairingsWhenTheRecordIsDamagedAndReplacesItWithTheNext(_ damaged: Data) throws {
        storage.record = damaged
        let store = try SunshineStore(storage: storage)
        #expect(store.computers.isEmpty)
        // The record stays until there's a pairing to keep.
        #expect(storage.record == damaged && storage.removals == 0)
        try store.save(linux)
        #expect(try SunshineStore(storage: storage).computers == [linux])
    }

    /// The app would otherwise offer to remove the Macs' record, which has
    /// nothing wrong with it.
    @Test func startsWithoutPairingsWhenTheKeychainGivesNoBytes() throws {
        storage.record = Data([1])
        storage.givesNoBytes()
        #expect(try SunshineStore(storage: storage).computers.isEmpty)
    }

    @Test func saysWhenTheKeychainIsLocked() {
        storage.refuse(.read, with: errSecInteractionNotAllowed)
        #expect(throws: DeviceIdentityError.notUnlocked) { try SunshineStore(storage: storage) }
    }

    // MARK: With the Macs

    @Test func listsMacsAndSunshineComputersTogetherEachAsWhatItIs() throws {
        let store = try pairings(macs: [LiveDiscovery.pairedStudio], sunshine: [linux])
        #expect(store.pairedHosts == [LiveDiscovery.pairedStudio, PairedHost(linux)])
        #expect(store.kind(of: LiveDiscovery.studio.id) == .mac)
        #expect(store.kind(of: linux.id) == .sunshine)
        #expect(store.kind(of: UUID()) == .mac)
    }

    @Test func keepsWhatACheckFoundInTheSunshinePairingItChecked() throws {
        let sunshine = try SunshineStore(storage: storage)
        try sunshine.save(linux)
        let macs = StandInPairings([])
        let store = DevicePairings(macs: macs, sunshine: sunshine)
        try store.save(PairedHost(linux.updated(name: "Office PC", host: "office-pc.local", port: 48989,
                                                lastIPv4: "192.168.1.30")))
        let kept = try #require(sunshine.computers.first)
        #expect(kept == linux.updated(name: "Office PC", host: "office-pc.local", port: 48989, lastIPv4: "192.168.1.30"))
        #expect(kept.pairingID == linux.pairingID && macs.saved.isEmpty)
    }

    @Test func aMacsPairingIsNeverReplacedByOneThatOnlySharesItsID() throws {
        let impostor = PairedComputer.computer(LiveDiscovery.studio.id, named: "Studio Mac", at: "studio.local",
                                               pairing: 3)
        let store = try pairings(macs: [LiveDiscovery.pairedStudio], sunshine: [])
        #expect(throws: DevicePairings.IsAPairedMac.self) { try store.save(impostor) }
        #expect(store.pairedHosts == [LiveDiscovery.pairedStudio])
    }

    @Test func aMacPairedInPlaceOfASunshineComputerIsAMac() throws {
        let store = try pairings(macs: [], sunshine: [linux])
        let mac = PairedHost(certificate: Data("New".utf8), pairID: Data([9]), hostID: linux.id, name: "Linux PC",
                             address: HostAddress(host: "linux-pc.local"))
        try store.save(mac)
        #expect(store.pairedHosts == [mac] && store.kind(of: linux.id) == .mac)
        #expect(try SunshineStore(storage: storage).computers.isEmpty)
    }

    @Test func forgetsEitherKind() throws {
        let store = try pairings(macs: [LiveDiscovery.pairedStudio], sunshine: [linux])
        try store.remove(linux.id)
        #expect(store.pairedHosts == [LiveDiscovery.pairedStudio])
        try store.remove(LiveDiscovery.studio.id)
        #expect(store.pairedHosts.isEmpty)
    }

    private func pairings(macs: [PairedHost], sunshine: [PairedComputer]) throws -> DevicePairings {
        let store = try SunshineStore(storage: storage)
        for computer in sunshine { try store.save(computer) }
        return DevicePairings(macs: StandInPairings(macs), sunshine: store)
    }
}
