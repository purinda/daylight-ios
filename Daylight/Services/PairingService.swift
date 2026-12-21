/// Why pairing didn't finish.
enum PairingFailure: Error, Equatable, Sendable {
    /// The PIN expired before the Mac's owner accepted it.
    case expired
    /// The Mac's owner declined, or the PIN entered on the Mac didn't match.
    case declined
    /// The Mac couldn't be reached.
    case unreachable
}

/// Pairs this device with Macs on this network, and keeps its pairings.
@MainActor
protocol PairingService: AnyObject {
    /// The Macs this device is paired with.
    var pairedMacs: [PairedMac] { get }

    /// Asks `mac` to pair with this device, named `deviceName` on the Mac,
    /// with `pin`. Returns once the Mac's owner has entered the PIN and
    /// accepted. Throws `PairingFailure`, or `CancellationError` when
    /// cancelled.
    func pair(with mac: NearbyMac, pin: PIN, deviceName: String) async throws -> PairedMac

    /// Removes the pairing from this device. The Mac keeps its record of
    /// this device until it is removed there.
    func forget(_ mac: MacID)
}
