import DaylightPairing
import Foundation
import GameStream
import os

/// This device's pairings with computers running Sunshine, in the Keychain,
/// as one record of their own. Each has its own key, so they need nothing of
/// this device's identity.
///
/// A record that's damaged is the same as none: the computers in it can be
/// paired with again, and nothing else depends on it, so it never keeps the
/// app from starting. The next pairing takes its place.
@MainActor
final class SunshineStore {
    /// The service the app's record is kept under.
    static let appService = "org.nerdstorm.daylight.ios.sunshine"

    /// The pairings, one per computer, in the order they were first made.
    private(set) var computers: [PairedComputer]
    private let storage: any DeviceIdentityStorage

    /// Reads the record. Throws if the Keychain refuses, as before this
    /// device is first unlocked.
    init(storage: any DeviceIdentityStorage) throws {
        self.storage = storage
        do {
            computers = try storage.read().map(Record.init)?.computers ?? []
        } catch DeviceIdentityError.invalidRecord {
            Logger(subsystem: "org.nerdstorm.daylight.ios", category: "start")
                .error("The record of Sunshine pairings is damaged, so none are used")
            computers = []
        }
    }

    /// The pairing that `host` stands for, if it's one of these.
    func computer(of host: PairedHost) -> PairedComputer? {
        computers.first { $0.id == host.hostID && $0.pairingID == host.pairID }
    }

    /// The pairings that `hosts` stand for, by host ID.
    func computers(of hosts: [PairedHost]) -> [UUID: PairedComputer] {
        Dictionary(hosts.compactMap(computer).map { ($0.id, $0) }) { first, _ in first }
    }

    /// Keeps `computer` in place of the pairing with the same computer, or
    /// as a new one. Throws if it can't, and keeps the pairings as they
    /// were.
    func save(_ computer: PairedComputer) throws {
        var computers = computers
        if let index = computers.firstIndex(where: { $0.id == computer.id }) {
            guard computers[index] != computer else { return }
            computers[index] = computer
        } else {
            computers.append(computer)
        }
        try write(computers)
    }

    /// Removes the pairing with the computer with ID `id`, if there is one.
    /// Throws if it can't, and keeps the pairings as they were.
    func remove(_ id: UUID) throws {
        guard computers.contains(where: { $0.id == id }) else { return }
        try write(computers.filter { $0.id != id })
    }

    private func write(_ computers: [PairedComputer]) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(Record(computers))
        if try !storage.create(data) { try storage.replace(data) }
        self.computers = computers
    }

    private struct Record: Codable {
        static let version = 1

        let version: Int
        let computers: [PairedComputer]

        init(_ computers: [PairedComputer]) {
            version = Self.version
            self.computers = computers
        }

        /// Reads a record. Throws `DeviceIdentityError.invalidRecord` if it
        /// isn't one this app writes.
        init(_ data: Data) throws {
            guard let record = try? PropertyListDecoder().decode(Record.self, from: data), record.version == Self.version,
                  Set(record.computers.map(\.id)).count == record.computers.count
            else { throw DeviceIdentityError.invalidRecord }
            self = record
        }
    }
}

extension PairedHost {
    /// A pairing with a computer running Sunshine, as discovery compares and
    /// lists pairings. Only GameStream can use it to connect.
    init(_ computer: PairedComputer) {
        self.init(certificate: computer.certificate, pairID: computer.pairingID, hostID: computer.id,
                  name: computer.name,
                  address: HostAddress(host: computer.host, port: computer.port, lastIPv4: computer.lastIPv4))
    }
}
