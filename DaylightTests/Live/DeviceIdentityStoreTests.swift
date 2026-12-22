import DaylightIdentity
import DaylightPairing
import Foundation
import os
import Security
import Testing
@testable import Daylight

/// This device's identity and pairings, kept as one record, on a stand-in
/// for the Keychain.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DeviceIdentityStoreTests {
    // MARK: The identity

    @Test func makesAnIdentityOnceAndKeepsIt() throws {
        let storage = StandInRecordStorage()
        let first = try DeviceIdentityStore(storage: storage)
        #expect(first.pairedHosts.isEmpty)
        #expect(storage.writes == 1)

        let again = try DeviceIdentityStore(storage: storage)
        #expect(again.identity.certificate == first.identity.certificate)
        #expect(storage.writes == 1)
    }

    @Test func takesTheIdentityAnotherStartMadeFirst() throws {
        let elsewhere = StandInRecordStorage()
        let first = try DeviceIdentityStore(storage: elsewhere)
        let storage = StandInRecordStorage()
        storage.isMadeFirst(as: try #require(elsewhere.record))

        let store = try DeviceIdentityStore(storage: storage)
        #expect(store.identity.certificate == first.identity.certificate)
        #expect(storage.record == elsewhere.record)
    }

    /// What the Keychain says until this device is first unlocked, and
    /// another refusal, each with the error it becomes.
    nonisolated static let refusals: [(OSStatus, DeviceIdentityError)] = [
        (errSecInteractionNotAllowed, .notUnlocked), (errSecNotAvailable, .keychain(errSecNotAvailable)),
    ]

    @Test(arguments: refusals)
    func neverMakesAnIdentityWhereTheRecordCantBeRead(_ status: OSStatus, _ error: DeviceIdentityError) {
        let storage = StandInRecordStorage()
        storage.refuse(.read, with: status)
        #expect(throws: error) { try DeviceIdentityStore(storage: storage) }
        #expect(storage.writes == 0)
    }

    /// A refusal to keep the first record is told apart from one to read a
    /// record, unless this device only needs unlocking.
    @Test(arguments: [(errSecInteractionNotAllowed, DeviceIdentityError.notUnlocked),
                      (errSecNotAvailable, .cannotKeepIdentity(errSecNotAvailable))])
    func keepsNoIdentityWhenTheKeychainRefusesTheFirstRecord(_ status: OSStatus, _ error: DeviceIdentityError) {
        let storage = StandInRecordStorage()
        storage.refuse(.create, with: status)
        #expect(throws: error) { try DeviceIdentityStore(storage: storage) }
        #expect(storage.record == nil && storage.writes == 0)
    }

    @Test(arguments: RecordDamage.allCases)
    func neverMakesAnIdentityOverARecordItCantUse(_ damage: RecordDamage) throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        try store.save(pairing(of: store, with: LiveDiscovery.studio))
        let damaged = try damage.apply(to: try #require(storage.record))
        storage.record = damaged

        #expect(throws: DeviceIdentityError.invalidRecord) { try DeviceIdentityStore(storage: storage) }
        #expect(storage.record == damaged)
    }

    // MARK: Starting again

    @Test(arguments: RecordDamage.allCases)
    func removesADamagedRecordSoTheNextStartMakesAnIdentity(_ damage: RecordDamage) throws {
        let storage = StandInRecordStorage()
        let old = try DeviceIdentityStore(storage: storage)
        try old.save(pairing(of: old, with: LiveDiscovery.studio))
        storage.record = try damage.apply(to: try #require(storage.record))

        try DeviceIdentityStore.removeDamagedRecord(from: storage)
        #expect(storage.record == nil)
        let new = try DeviceIdentityStore(storage: storage)
        #expect(new.pairedHosts.isEmpty)
        #expect(new.identity.certificate != old.identity.certificate)
    }

    /// The Keychain can also answer with something other than a record's
    /// bytes, which stops a start in the same way.
    @Test func removesARecordTheKeychainGivesNoBytesFor() throws {
        let storage = StandInRecordStorage()
        storage.record = Data([1])
        storage.givesNoBytes()
        #expect(throws: DeviceIdentityError.invalidRecord) { try DeviceIdentityStore(storage: storage) }
        try DeviceIdentityStore.removeDamagedRecord(from: storage)
        #expect(storage.record == nil)
    }

    @Test func neverRemovesARecordThatCanBeRead() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let studio = pairing(of: store, with: LiveDiscovery.studio)
        try store.save(studio)
        let record = storage.record
        // A start found it damaged, but it reads well now.
        storage.record = Data("damaged".utf8)
        #expect(throws: DeviceIdentityError.invalidRecord) { try DeviceIdentityStore(storage: storage) }
        storage.record = record

        #expect(throws: NoDamagedRecord()) { try DeviceIdentityStore.removeDamagedRecord(from: storage) }
        #expect(storage.record == record && storage.removals == 0)
        #expect(try DeviceIdentityStore(storage: storage).pairedHosts == [studio])
    }

    @Test func removesNothingWhereThereIsNoRecord() {
        let storage = StandInRecordStorage()
        #expect(throws: NoDamagedRecord()) { try DeviceIdentityStore.removeDamagedRecord(from: storage) }
        #expect(storage.removals == 0 && storage.writes == 0)
    }

    @Test(arguments: refusals)
    func neverRemovesARecordTheKeychainRefusesToRead(_ status: OSStatus, _ error: DeviceIdentityError) {
        let storage = StandInRecordStorage()
        let damaged = Data("damaged".utf8)
        storage.record = damaged
        storage.refuse(.read, with: status)
        #expect(throws: error) { try DeviceIdentityStore.removeDamagedRecord(from: storage) }
        #expect(storage.record == damaged && storage.removals == 0)
    }

    @Test func saysWhenADamagedRecordCantBeRemovedAndKeepsIt() {
        let storage = StandInRecordStorage()
        let damaged = Data("damaged".utf8)
        storage.record = damaged
        storage.refuse(.remove, with: errSecNotAvailable)
        #expect(throws: DeviceIdentityError.keychain(errSecNotAvailable)) {
            try DeviceIdentityStore.removeDamagedRecord(from: storage)
        }
        #expect(storage.record == damaged && storage.writes == 0)
    }

    // MARK: Pairings

    @Test func keepsEachPairingWithItsIdentityAcrossRuns() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let studio = pairing(of: store, with: LiveDiscovery.studio)
        let air = pairing(of: store, with: LiveDiscovery.air)
        try store.save(studio)
        try store.save(air)
        #expect(store.pairedHosts == [studio, air])

        let again = try DeviceIdentityStore(storage: storage)
        #expect(again.identity.certificate == store.identity.certificate)
        #expect(again.pairedHosts == [studio, air])
    }

    @Test func savesAPairingInPlaceOfTheOneWithTheSameMac() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let studio = pairing(of: store, with: LiveDiscovery.studio)
        let air = pairing(of: store, with: LiveDiscovery.air)
        try store.save(studio)
        try store.save(air)

        let renamed = pairing(of: store, with: LiveDiscovery.studio, named: "Studio")
        try store.save(renamed)
        #expect(store.pairedHosts == [renamed, air])
        #expect(try DeviceIdentityStore(storage: storage).pairedHosts == [renamed, air])
    }

    @Test func writesNothingForAPairingItKeepsAlready() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let studio = pairing(of: store, with: LiveDiscovery.studio)
        try store.save(studio)
        let writes = storage.writes
        try store.save(studio)
        #expect(storage.writes == writes)
    }

    @Test func removesAPairing() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let studio = pairing(of: store, with: LiveDiscovery.studio)
        let air = pairing(of: store, with: LiveDiscovery.air)
        try store.save(studio)
        try store.save(air)

        try store.remove(LiveDiscovery.studio.id)
        #expect(store.pairedHosts == [air])
        #expect(try DeviceIdentityStore(storage: storage).pairedHosts == [air])

        // Removing a pairing it doesn't keep writes nothing.
        let writes = storage.writes
        try store.remove(LiveDiscovery.studio.id)
        #expect(storage.writes == writes)
    }

    @Test func keepsThePairingsAsTheyWereWhenTheKeychainRefusesAWrite() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let studio = pairing(of: store, with: LiveDiscovery.studio)
        try store.save(studio)
        storage.refuse(.replace, with: errSecInteractionNotAllowed)

        #expect(throws: DeviceIdentityError.notUnlocked) {
            try store.save(pairing(of: store, with: LiveDiscovery.air))
        }
        #expect(throws: DeviceIdentityError.notUnlocked) {
            try store.remove(LiveDiscovery.studio.id)
        }
        #expect(store.pairedHosts == [studio])
        #expect(try DeviceIdentityStore(storage: storage).pairedHosts == [studio])
    }

    /// Only a first record can fail to be kept: one that's there already
    /// still is.
    @Test func saysTheKeychainRefusedToChangeARecordItKeeps() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        storage.refuse(.replace, with: errSecNotAvailable)
        #expect(throws: DeviceIdentityError.keychain(errSecNotAvailable)) {
            try store.save(pairing(of: store, with: LiveDiscovery.studio))
        }
    }

    @Test func refusesAPairingThatWouldMakeTheRecordTooLargeToReadAgain() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let studio = pairing(of: store, with: LiveDiscovery.studio)
        try store.save(studio)

        let oversized = pairing(of: store, with: LiveDiscovery.air, named: String(repeating: "A", count: 256 * 1024))
        #expect(throws: DeviceIdentityError.invalidRecord) { try store.save(oversized) }
        #expect(store.pairedHosts == [studio])
        #expect(try DeviceIdentityStore(storage: storage).pairedHosts == [studio])
    }

    @Test func refusesAPairingItsIdentityDidntMake() throws {
        let storage = StandInRecordStorage()
        let store = try DeviceIdentityStore(storage: storage)
        let other = try DeviceIdentity.generate()
        let certificate = Data("Studio Mac's certificate".utf8)
        let foreign = PairedHost(certificate: certificate,
                                 pairID: PairID.derive(hostCertificate: certificate,
                                                       clientCertificate: other.certificate),
                                 hostID: LiveDiscovery.studio.id, name: "Studio Mac",
                                 address: HostAddress(host: "studio.local"))

        #expect(throws: DeviceIdentityError.invalidRecord) { try store.save(foreign) }
        #expect(store.pairedHosts.isEmpty)
        #expect(storage.writes == 1)
    }

    /// A pairing `store`'s identity made with the Mac of `host`, as
    /// DaylightPairing makes it.
    private func pairing(of store: DeviceIdentityStore, with host: StandInChecks.Host,
                         named name: String? = nil) -> PairedHost {
        let certificate = Data("\(host.name)'s certificate".utf8)
        return PairedHost(certificate: certificate,
                          pairID: PairID.derive(hostCertificate: certificate,
                                                clientCertificate: store.identity.certificate),
                          hostID: host.id, name: name ?? host.name,
                          address: HostAddress(host: "192.168.1.20"))
    }
}

/// Ways a stored record can be one the store never wrote.
enum RecordDamage: CaseIterable, Sendable, CustomTestStringConvertible {
    case empty
    case notAPropertyList
    case laterVersion
    case noPairings
    case notAKey
    case anotherKey
    case pairingAnotherIdentityMade
    case sameMacTwice
    case tooLarge

    var testDescription: String { "\(self)" }

    struct Unreadable: Error {}

    func apply(to record: Data) throws -> Data {
        guard var archive = try PropertyListSerialization.propertyList(from: record, format: nil) as? [String: Any],
              var pairings = archive["pairings"] as? [[String: Any]], !pairings.isEmpty else { throw Unreadable() }
        switch self {
        case .empty:
            return Data()
        case .notAPropertyList:
            return Data("Studio Mac".utf8)
        case .laterVersion:
            archive["version"] = 2
        case .noPairings:
            archive["pairings"] = nil
        case .notAKey:
            archive["key"] = Data([1, 2, 3])
        case .anotherKey:
            let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary
            guard let key = SecKeyCreateRandomKey(attributes, nil),
                  let bytes = SecKeyCopyExternalRepresentation(key, nil) as Data? else { throw Unreadable() }
            archive["key"] = bytes
        case .pairingAnotherIdentityMade:
            pairings[0]["pairID"] = Data(repeating: 7, count: 32)
            archive["pairings"] = pairings
        case .sameMacTwice:
            archive["pairings"] = pairings + pairings
        case .tooLarge:
            // Unknown keys are otherwise ignored.
            archive["padding"] = Data(count: 256 * 1024)
        }
        return try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0)
    }
}

/// This device's record, kept in memory as the Keychain keeps it.
final class StandInRecordStorage: DeviceIdentityStorage {
    /// A call the Keychain can refuse.
    enum Call: Sendable {
        case read, create, replace, remove
    }

    private struct State: Sendable {
        var record: Data?
        var refused: [Call: OSStatus] = [:]
        var writes = 0
        var removals = 0
        var givesNoBytes = false
        /// The record another start makes just before this one's first.
        var madeFirst: Data?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    /// The record, as the Keychain keeps it.
    var record: Data? {
        get { state.withLock { $0.record } }
        set { state.withLock { $0.record = newValue } }
    }

    /// How many records were made or replaced.
    var writes: Int {
        state.withLock { $0.writes }
    }

    /// How many times the record was removed.
    var removals: Int {
        state.withLock { $0.removals }
    }

    /// Has the Keychain find the record but give no bytes for it.
    func givesNoBytes() {
        state.withLock { $0.givesNoBytes = true }
    }

    /// Has the Keychain refuse `call` from now on, with `status`.
    func refuse(_ call: Call, with status: OSStatus) {
        state.withLock { $0.refused[call] = status }
    }

    /// Has another start make `record` just before this one makes its own.
    func isMadeFirst(as record: Data) {
        state.withLock { $0.madeFirst = record }
    }

    func read() throws -> Data? {
        try state.withLock { state in
            if let status = state.refused[.read] { throw DeviceIdentityError.refused(status) }
            if state.record != nil, state.givesNoBytes { throw DeviceIdentityError.invalidRecord }
            return state.record
        }
    }

    func create(_ data: Data) throws -> Bool {
        try state.withLock { state in
            if let status = state.refused[.create] { throw DeviceIdentityError.refused(status) }
            if let first = state.madeFirst {
                state.record = first
                state.madeFirst = nil
            }
            guard state.record == nil else { return false }
            state.record = data
            state.writes += 1
            return true
        }
    }

    func replace(_ data: Data) throws {
        try state.withLock { state in
            if let status = state.refused[.replace] { throw DeviceIdentityError.refused(status) }
            guard state.record != nil else { throw DeviceIdentityError.refused(errSecItemNotFound) }
            state.record = data
            state.writes += 1
        }
    }

    func remove() throws {
        try state.withLock { state in
            if let status = state.refused[.remove] { throw DeviceIdentityError.refused(status) }
            guard state.record != nil else { throw DeviceIdentityError.refused(errSecItemNotFound) }
            state.record = nil
            state.removals += 1
        }
    }
}
