/// Why pairing didn't finish (section 4.2). Where the protocol can't tell
/// two cases apart, the service reports the one they share a message with.
/// DaylightPairing's `PairingError` maps onto these one for one, except
/// that `noHost` and `unreachable` are both `notAnswering`.
enum PairingFailure: Error, Equatable, Sendable {
    /// The Mac's owner chose Decline.
    case declined
    /// The PIN expired before the Mac's owner confirmed it. The Mac's
    /// request lasts 90 seconds.
    case expired
    /// The PIN entered on the Mac didn't match.
    case wrongPIN
    /// The Mac stopped answering.
    case notAnswering
    /// The Mac's identity couldn't be verified.
    case unverified
    /// The Mac is pairing with another device.
    case busy
    /// This device couldn't make random bytes or use its own key.
    case failed
}

/// Pairs this device with Macs on this network, and keeps its pairings.
@MainActor
protocol PairingService: AnyObject {
    /// The Macs this device is paired with.
    var pairedMacs: [PairedMac] { get }

    /// The name Macs show for this device, such as "Device 1A2B3C4D":
    /// "Device" and the first four bytes of the SHA-256 of its pairing
    /// certificate, in hex. A Mac never shows a name a device sends, because
    /// nothing authenticates it, so the app sends none.
    var nameOnMacs: String { get }

    /// Asks `mac` to pair with this device with `pin`. Returns once the
    /// Mac's owner has entered the PIN and accepted. Throws
    /// `PairingFailure`, or `CancellationError` when cancelled.
    func pair(with mac: NearbyMac, pin: PIN) async throws -> PairedMac

    /// Removes the pairing from this device. The Mac keeps its record of
    /// this device until it is removed there.
    func forget(_ mac: MacID)
}
