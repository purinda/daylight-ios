/// Why pairing didn't finish (section 4.2). Where the protocol can't tell
/// two cases apart, the service reports the one they share a message with.
/// DaylightPairing's `PairingError` maps onto these one for one, except
/// that `noHost` and `unreachable` are both `notAnswering`, and
/// `localNetworkDenied` is `LocalNetworkDenied`.
enum PairingFailure: Error, Equatable, Sendable {
    /// The Mac's owner chose Decline.
    case declined
    /// The PIN expired before the Mac's owner confirmed it. The Mac's
    /// request lasts 90 seconds, and Sunshine's 5 minutes.
    case expired
    /// The PIN entered on the Mac didn't match.
    case wrongPIN
    /// The Mac stopped answering.
    case notAnswering
    /// The Mac's identity couldn't be verified.
    case unverified
    /// The computer turned out to be a Mac whose Daylight is too old to say
    /// so before pairing, and it can't pair as anything else.
    case outdated
    /// The Mac is pairing with another device.
    case busy
    /// This device couldn't make random bytes or use its own key.
    case failed
}

/// Pairs this device with Macs, and with computers running Sunshine, on
/// this network, and keeps its pairings.
@MainActor
protocol PairingService: AnyObject {
    /// The Macs this device is paired with.
    var pairedMacs: [PairedMac] { get }

    /// The name Macs show for this device, such as "Device 1A2B3C4D":
    /// "Device" and the first four bytes of the SHA-256 of its pairing
    /// certificate, in hex. A Mac never shows a name a device sends, because
    /// nothing authenticates it, so the app sends none.
    var nameOnMacs: String { get }

    /// Starts a request to pair with `mac`: makes the PIN this device
    /// shows, which the Mac's owner enters on the Mac, and says when the
    /// Mac withdraws the request, 90 seconds on, or 5 minutes on for a
    /// computer running Sunshine. Nothing is sent yet.
    /// Nothing may log the PIN's digits. Throws `PairingFailure.failed`
    /// when this device can't make random bytes.
    func begin(with mac: NearbyMac) throws -> PairingRequest

    /// Sends `request` to its Mac and waits for the Mac's owner to answer.
    /// Returns once the owner has entered the PIN and accepted, with the
    /// pairing saved in place of any earlier pairing with the same Mac.
    /// Throws `PairingFailure`, `.expired` once the request runs out,
    /// `LocalNetworkDenied`, or `CancellationError` when cancelled, which
    /// withdraws the request.
    ///
    /// Once the pairing is saved, the service tells discovery, through
    /// `LiveDiscoveryService.pairingMade(_:)` in the app, so that the Mac
    /// is reported as paired where it paired, since pairing proved it
    /// there. Discovery reads the saved pairing to decide whether a check
    /// still running counts as proof, so telling it sooner would leave the
    /// Mac unproven.
    func pair(_ request: PairingRequest) async throws -> PairedMac

    /// Removes the pairing from this device. The Mac keeps its record of
    /// this device until it is removed there. Throws if the pairing can't be
    /// removed, as when the Keychain refuses, and keeps it then.
    ///
    /// Once the pairing is gone, the service tells discovery, through
    /// `LiveDiscoveryService.pairingRemoved(_:)` in the app, so that a
    /// host that claimed the Mac's ID is one to pair with from then on:
    /// Forget, then pairing again, is the way back from a Mac that removed
    /// this device (see `NearbyMac.isPaired`). Otherwise the Mac would
    /// vanish from Macs until looking started again.
    func forget(_ mac: MacID) throws
}
