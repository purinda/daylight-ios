import DaylightIdentity
import DaylightPairing
import Foundation
import Security
import Testing
@testable import Daylight

/// This device's record in the Keychain of the simulator the tests run on.
/// Each test keeps its record under a service of its own, never the app's,
/// and removes it when it ends.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DeviceKeychainStorageTests {
    @Test func keepsTheAppsRecordUnderItsOwnService() {
        #expect(DeviceKeychainStorage().service == "org.nerdstorm.daylight.ios.pairing")
    }

    @Test func keepsOneRecordUnderItsService() throws {
        try withKeychain { storage throws in
            #expect(try storage.read() == nil)
            #expect(try storage.create(Data("first".utf8)))
            #expect(try storage.read() == Data("first".utf8))
            // A record made first stays.
            #expect(try !storage.create(Data("second".utf8)))
            #expect(try storage.read() == Data("first".utf8))
            try storage.replace(Data("second".utf8))
            #expect(try storage.read() == Data("second".utf8))
            try withKeychain { other throws in
                #expect(try other.read() == nil)
            }
        }
    }

    @Test func neverMakesARecordInPlaceOfReplacingOne() throws {
        try withKeychain { storage throws in
            #expect(throws: DeviceIdentityError.keychain(errSecItemNotFound)) { try storage.replace(Data([1])) }
            #expect(try storage.read() == nil)
        }
    }

    @Test func removesOnlyTheRecordUnderItsService() throws {
        try withKeychain { storage throws in
            #expect(throws: DeviceIdentityError.keychain(errSecItemNotFound)) { try storage.remove() }
            #expect(try storage.create(Data([1])))
            try withKeychain { other throws in
                #expect(try other.create(Data([2])))
                try storage.remove()
                #expect(try storage.read() == nil)
                #expect(try other.read() == Data([2]))
            }
        }
    }

    @Test func startsAgainInPlaceOfADamagedRecord() throws {
        try withKeychain { storage throws in
            #expect(try storage.create(Data("damaged".utf8)))
            #expect(throws: DeviceIdentityError.invalidRecord) { try DeviceIdentityStore(storage: storage) }
            try DeviceIdentityStore.removeDamagedRecord(from: storage)
            #expect(try storage.read() == nil)

            let store = try DeviceIdentityStore(storage: storage)
            #expect(store.pairedHosts.isEmpty)
            #expect(throws: NoDamagedRecord()) { try DeviceIdentityStore.removeDamagedRecord(from: storage) }
            #expect(try DeviceIdentityStore(storage: storage).identity.certificate == store.identity.certificate)
        }
    }

    @Test func takesOnlyAMissingRecordForNone() throws {
        #expect(try DeviceKeychainStorage.record(nil, status: errSecItemNotFound) == nil)
        #expect(try DeviceKeychainStorage.record(Data([1]) as CFData, status: errSecSuccess) == Data([1]))
        // What the Keychain says until this device is first unlocked.
        #expect(throws: DeviceIdentityError.notUnlocked) {
            try DeviceKeychainStorage.record(nil, status: errSecInteractionNotAllowed)
        }
        #expect(throws: DeviceIdentityError.keychain(errSecNotAvailable)) {
            try DeviceKeychainStorage.record(nil, status: errSecNotAvailable)
        }
        #expect(throws: DeviceIdentityError.invalidRecord) {
            try DeviceKeychainStorage.record(nil, status: errSecSuccess)
        }
    }

    @Test func takesOnlyAnAcceptedRecordForMade() throws {
        #expect(try DeviceKeychainStorage.wasMade(status: errSecSuccess))
        #expect(try !DeviceKeychainStorage.wasMade(status: errSecDuplicateItem))
        #expect(throws: DeviceIdentityError.notUnlocked) {
            try DeviceKeychainStorage.wasMade(status: errSecInteractionNotAllowed)
        }
        #expect(throws: DeviceIdentityError.keychain(errSecNotAvailable)) {
            try DeviceKeychainStorage.wasMade(status: errSecNotAvailable)
        }
    }

    @Test func keepsTheRecordOnThisDeviceReadableOnceItHasBeenUnlocked() throws {
        try withKeychain { storage throws in
            #expect(try storage.create(Data([1])))
            let query = [kSecClass: kSecClassGenericPassword, kSecAttrService: storage.service,
                         kSecReturnAttributes: true] as CFDictionary
            var item: CFTypeRef?
            #expect(SecItemCopyMatching(query, &item) == errSecSuccess)
            let attributes = try #require(item as? [String: Any])
            #expect(attributes[kSecAttrAccessible as String] as? String
                    == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
            #expect(attributes[kSecAttrSynchronizable as String] as? Bool != true)
        }
    }

    @Test func keepsTheIdentityAndPairingsAcrossRuns() throws {
        try withKeychain { storage throws in
            let store = try DeviceIdentityStore(storage: storage)
            let certificate = Data("Studio Mac's certificate".utf8)
            let studio = PairedHost(certificate: certificate,
                                    pairID: PairID.derive(hostCertificate: certificate,
                                                          clientCertificate: store.identity.certificate),
                                    hostID: LiveDiscovery.studio.id, name: "Studio Mac",
                                    address: HostAddress(host: "studio.local", lastIPv4: "192.168.1.20"))
            try store.save(studio)

            let again = try DeviceIdentityStore(storage: storage)
            #expect(again.identity.certificate == store.identity.certificate)
            #expect(again.identity.nameOnMac == store.identity.nameOnMac)
            #expect(again.pairedHosts == [studio])
        }
    }

    /// Runs `body` with storage under a service of its own, which it removes
    /// afterwards.
    private func withKeychain(_ body: (DeviceKeychainStorage) throws -> Void) throws {
        let storage = DeviceKeychainStorage(service: "org.nerdstorm.daylight.ios.tests.\(UUID().uuidString)")
        defer {
            SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: storage.service] as CFDictionary)
        }
        try body(storage)
    }
}
