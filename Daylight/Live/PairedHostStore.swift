import DaylightPairing

/// Where this device keeps its pairings with Macs, as DaylightPairing makes
/// them: one per Mac, by host ID. Pairing saves each pairing it makes there,
/// and discovery checks the Macs it finds against them.
@MainActor
protocol PairedHostStore: AnyObject {
    /// This device's pairings, one per Mac.
    var pairedHosts: [PairedHost] { get }

    /// Keeps `host` in place of the pairing with the same Mac, by host ID: a
    /// pairing as a check returns it, with the name and address the Mac has
    /// now.
    func save(_ host: PairedHost)
}
