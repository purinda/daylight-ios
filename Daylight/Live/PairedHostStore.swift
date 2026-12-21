import DaylightPairing
import Foundation

/// Where this device keeps its pairings with Macs, as DaylightPairing makes
/// them: one per Mac, by host ID. Pairing saves each pairing it makes there
/// and removes each one forgotten, and discovery checks the Macs it finds
/// against them.
@MainActor
protocol PairedHostStore: AnyObject {
    /// This device's pairings, one per Mac.
    var pairedHosts: [PairedHost] { get }

    /// Keeps `host` in place of the pairing with the same Mac, by host ID,
    /// or as a new one: a pairing as pairing makes it, or as a check returns
    /// it, with the name and address the Mac has now. Throws if it can't,
    /// and keeps the pairings as they were.
    func save(_ host: PairedHost) throws

    /// Removes the pairing with the Mac with host ID `id`, if there is one.
    /// Throws if it can't, and keeps the pairings as they were.
    func remove(_ id: UUID) throws
}
