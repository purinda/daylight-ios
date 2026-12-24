import DaylightIdentity
import DaylightPairing
import Foundation
import Security

/// Where this device keeps its record: its pairing identity and its
/// pairings, as one item. The Keychain keeps it, with
/// `DeviceKeychainStorage`; tests use a stand-in.
protocol DeviceIdentityStorage: Sendable {
    /// The record, or nil only when there is none. Throws if it can't be
    /// read, as while this device is locked after it starts, so a record
    /// that exists is never taken for none.
    func read() throws -> Data?

    /// Saves `data` as the record, if there is none. Returns false, and
    /// keeps the record there, if there is one already.
    func create(_ data: Data) throws -> Bool

    /// Replaces the record with `data` in one write. Throws if there is no
    /// record, and never makes one.
    func replace(_ data: Data) throws

    /// Removes the record for good. Throws if it can't, and keeps it then.
    func remove() throws
}

/// Why this device's record couldn't be read, made or written.
enum DeviceIdentityError: Error, Equatable {
    /// The record isn't one this app writes: it doesn't decode, its identity
    /// is unusable, or it keeps a pairing its identity didn't make.
    case invalidRecord
    /// This device couldn't make a key, or a certificate for it.
    case cannotMakeIdentity
    /// This device made its first identity, but the Keychain refused to keep
    /// it, with this status. There was no record before, and there is none
    /// now.
    case cannotKeepIdentity(OSStatus)
    /// This device hasn't been unlocked since it restarted, so the Keychain
    /// gives nobody the record yet.
    case notUnlocked
    /// The Keychain refused for another reason, with this status.
    case keychain(OSStatus)

    /// Why the Keychain refused with `status`. The record can be read from
    /// the first unlock after a restart on, even while this device is
    /// locked, so the Keychain says it's locked away only before that.
    static func refused(_ status: OSStatus) -> DeviceIdentityError {
        status == errSecInteractionNotAllowed ? .notUnlocked : .keychain(status)
    }
}

/// Nothing was removed, because there is no damaged record: this device's
/// record can be read, or there is none. The app can start as usual.
struct NoDamagedRecord: Error, Equatable {}

/// This device's pairing identity and its pairings with Macs, kept as one
/// record, so they are always written together: a pairing is only ever
/// kept with the identity that made it.
///
/// As the Mac host's `HostIdentityStore` does, it makes an identity only
/// when there is no record, and throws on any other failure. An identity
/// made again over a record it couldn't read would be a new device, which
/// none of the Macs this device paired with know.
///
/// The app makes one as it starts, and discovery and pairing share it.
@MainActor
final class DeviceIdentityStore: PairedHostStore {
    /// This device's identity, as Macs know it.
    let identity: DeviceIdentity
    /// This device's pairings, one per Mac, in the order they were first
    /// made.
    private(set) var pairedHosts: [PairedHost]

    private let storage: any DeviceIdentityStorage
    /// The identity's key, as the record keeps it.
    private let key: Data

    /// Reads this device's record, or makes one with a new identity if
    /// there is none. Throws `DeviceIdentityError` if the record can't be
    /// read or isn't usable, or the first one can't be made or kept, and
    /// changes nothing then.
    init(storage: any DeviceIdentityStorage, now: Date = Date()) throws {
        self.storage = storage
        let record: Record
        if let kept = try Record.kept(in: storage) {
            record = kept
        } else {
            let made = try Record.made(now: now)
            if try made.isKeptFirst(in: storage) {
                record = made
            } else {
                // Another start made the record first. Never replace its
                // identity.
                guard let first = try Record.kept(in: storage) else { throw DeviceIdentityError.invalidRecord }
                record = first
            }
        }
        identity = record.identity
        key = record.key
        pairedHosts = record.pairings
    }

    /// Removes the record kept in `storage` for good if it's damaged, once
    /// the person has chosen to start again without it. The next start then
    /// makes a new identity, which no Mac knows.
    ///
    /// It reads the record again first, and removes it only if that finds it
    /// damaged too. It throws `NoDamagedRecord` if the record can be read
    /// now or there is none, and `DeviceIdentityError` if the Keychain
    /// refuses to read or remove it. Whenever it throws, nothing changed.
    /// Nothing else removes the record.
    static func removeDamagedRecord(from storage: any DeviceIdentityStorage) throws {
        do {
            _ = try Record.kept(in: storage)
        } catch DeviceIdentityError.invalidRecord {
            return try storage.remove()
        }
        throw NoDamagedRecord()
    }

    /// Every pairing in this record is with a Mac.
    func kind(of id: UUID) -> ComputerKind { .mac }

    func save(_ host: PairedHost) throws {
        // A pairing this identity didn't make could never be proven.
        guard host.pairID == PairID.derive(hostCertificate: host.certificate,
                                           clientCertificate: identity.certificate) else {
            throw DeviceIdentityError.invalidRecord
        }
        var pairings = pairedHosts
        if let index = pairings.firstIndex(where: { $0.hostID == host.hostID }) {
            guard pairings[index] != host else { return }
            pairings[index] = host
        } else {
            pairings.append(host)
        }
        try write(pairings)
    }

    func remove(_ id: UUID) throws {
        guard pairedHosts.contains(where: { $0.hostID == id }) else { return }
        try write(pairedHosts.filter { $0.hostID != id })
    }

    /// Writes the record with `pairings`, then keeps them.
    private func write(_ pairings: [PairedHost]) throws {
        try storage.replace(try Record(key: key, identity: identity, pairings: pairings).encoded())
        pairedHosts = pairings
    }
}

extension DeviceIdentityStore {
    /// The record, checked as it's read and written.
    private struct Record {
        /// The most a record may take: room for a couple of hundred
        /// pairings.
        static let limit = 256 * 1024

        /// The identity's RSA key, in PKCS #1, as
        /// `SecKeyCopyExternalRepresentation` gives it.
        let key: Data
        let identity: DeviceIdentity
        let pairings: [PairedHost]

        init(key: Data, identity: DeviceIdentity, pairings: [PairedHost]) {
            self.key = key
            self.identity = identity
            self.pairings = pairings
        }

        /// The record `storage` keeps, or nil if there is none.
        static func kept(in storage: any DeviceIdentityStorage) throws -> Record? {
            try storage.read().map(Record.init)
        }

        /// A record with a new identity and no pairings.
        static func made(now: Date) throws -> Record {
            let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048]
            guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, nil),
                  let bytes = SecKeyCopyExternalRepresentation(key, nil) as Data?,
                  let identity = try? DeviceIdentity.issue(for: key, now: now) else {
                throw DeviceIdentityError.cannotMakeIdentity
            }
            return Record(key: bytes, identity: identity, pairings: [])
        }

        /// Keeps this record, just made, as the first in `storage`. Returns
        /// false, and changes nothing, if another start's is there already.
        func isKeptFirst(in storage: any DeviceIdentityStorage) throws -> Bool {
            do {
                return try storage.create(try encoded())
            } catch DeviceIdentityError.keychain(let status) {
                throw DeviceIdentityError.cannotKeepIdentity(status)
            }
        }

        /// Reads a record, if it's one this app writes: its key and
        /// certificate belong together, and it keeps each Mac's pairing once,
        /// as its identity made it.
        init(_ data: Data) throws {
            let keyAttributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA,
                                                  kSecAttrKeyClass: kSecAttrKeyClassPrivate]
            guard !data.isEmpty, data.count <= Self.limit,
                  let archive = try? PropertyListDecoder().decode(Archive.self, from: data),
                  archive.version == Archive.version,
                  let key = SecKeyCreateWithData(archive.key as CFData, keyAttributes as CFDictionary, nil),
                  let identity = try? DeviceIdentity(privateKey: key, certificate: archive.certificate)
            else { throw DeviceIdentityError.invalidRecord }
            var macs = Set<UUID>()
            for pairing in archive.pairings {
                guard macs.insert(pairing.hostID).inserted,
                      pairing.pairID == PairID.derive(hostCertificate: pairing.certificate,
                                                      clientCertificate: archive.certificate) else {
                    throw DeviceIdentityError.invalidRecord
                }
            }
            self.init(key: archive.key, identity: identity, pairings: archive.pairings)
        }

        /// The record as it's stored: a binary property list.
        func encoded() throws -> Data {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let archive = Archive(version: Archive.version, key: key, certificate: identity.certificate,
                                  pairings: pairings)
            guard let data = try? encoder.encode(archive), data.count <= Self.limit else {
                throw DeviceIdentityError.invalidRecord
            }
            return data
        }
    }

    /// The record's stored form. Changing it needs a new version, and a way
    /// to read the old one.
    ///
    /// It also needs a screen of its own for a record from a newer version,
    /// as after going back to an older Daylight. While there is only one
    /// version, any other counts as damaged, and Start Again would remove
    /// pairings that a newer Daylight can still read.
    private struct Archive: Codable {
        static let version = 1

        let version: Int
        let key: Data
        /// The identity's certificate, in DER.
        let certificate: Data
        /// Each pairing as DaylightPairing encodes it.
        let pairings: [PairedHost]
    }
}
