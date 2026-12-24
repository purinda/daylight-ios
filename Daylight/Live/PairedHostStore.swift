import DaylightPairing
import Foundation
import GameStream

/// Where this device keeps its pairings, one per computer, by host ID.
/// Discovery checks the computers it finds against them.
@MainActor
protocol PairedHostStore: AnyObject {
    /// This device's pairings, one per computer.
    var pairedHosts: [PairedHost] { get }

    /// What the paired computer with host ID `id` runs, as this device
    /// paired with it: a Mac, if it isn't paired with one.
    func kind(of id: UUID) -> ComputerKind

    /// Keeps `host` in place of the pairing with the same computer, by host
    /// ID, or as a new one with a Mac: a pairing as pairing with a Mac makes
    /// it, or as a check returns it, with the name and address the computer
    /// has now. Throws if it can't, and keeps the pairings as they were.
    func save(_ host: PairedHost) throws

    /// Removes the pairing with the computer with host ID `id`, if there is
    /// one. Throws if it can't, and keeps the pairings as they were.
    func remove(_ id: UUID) throws
}

/// The same, for pairing, which makes pairings with Sunshine too.
@MainActor
protocol PairingStore: PairedHostStore {
    /// Keeps a new pairing with a computer running Sunshine, in place of
    /// any with the same computer. Throws if it can't, or if a paired Mac
    /// has its ID, and keeps the pairings as they were.
    func save(_ computer: PairedComputer) throws
}

/// Everything this device is paired with: the Macs, in the record with this
/// device's identity, and the computers running Sunshine, in theirs.
@MainActor
final class DevicePairings: PairingStore {
    private let macs: any PairedHostStore
    private let sunshine: SunshineStore

    init(macs: any PairedHostStore, sunshine: SunshineStore) {
        self.macs = macs
        self.sunshine = sunshine
    }

    var pairedHosts: [PairedHost] {
        let macs = macs.pairedHosts
        return macs + sunshine.computers.filter { computer in !macs.contains { $0.hostID == computer.id } }
            .map { PairedHost($0) }
    }

    func kind(of id: UUID) -> ComputerKind {
        let isMac = macs.pairedHosts.contains { $0.hostID == id }
        return !isMac && sunshine.computers.contains { $0.id == id } ? .sunshine : .mac
    }

    func save(_ host: PairedHost) throws {
        if let computer = sunshine.computer(of: host) {
            let address = host.address
            return try sunshine.save(computer.updated(name: host.name, host: address.host, port: address.port,
                                                      lastIPv4: address.lastIPv4))
        }
        try macs.save(host)
        // It runs Daylight now, so its old pairing leads nowhere. One that
        // can't be removed is ignored, and goes when the Mac is forgotten.
        try? sunshine.remove(host.hostID)
    }

    func save(_ computer: PairedComputer) throws {
        guard !macs.pairedHosts.contains(where: { $0.hostID == computer.id }) else { throw IsAPairedMac() }
        try sunshine.save(computer)
    }

    /// A computer running Sunshine gave the ID of a Mac this device is
    /// paired with, so the pairing with the Mac stays.
    struct IsAPairedMac: Error {}

    func remove(_ id: UUID) throws {
        try macs.remove(id)
        try sunshine.remove(id)
    }
}
