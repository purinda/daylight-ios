/// A change in what the app can see on this network.
enum DiscoveryUpdate: Equatable, Sendable {
    /// The Macs hosting on this network now. A Mac is reported as paired
    /// only once it has proved it over a connection pinned to its
    /// certificate: each Bonjour host is checked against this device's
    /// pairings with DaylightPairing's `PairedHostCheck.find(among:at:)`. A
    /// Mac just paired is reported as paired, since pairing proved it.
    /// Before reporting a Mac a check found, the service saves the pairing
    /// the check returned in place of the stored one, keyed by host ID, so
    /// the Mac's name and address follow it. Each Mac is reported once,
    /// however it was found.
    case found([NearbyMac])
    /// iOS denied Local Network access, so the app can't look.
    case localNetworkDenied
}

/// Why no Mac was found at an address.
enum AddressFailure: Error, Equatable, Sendable {
    /// Nothing answered as a Mac that is hosting.
    case noAnswer
}

/// iOS denied Local Network access, so nothing on this network can be
/// reached. Macs explains it, rather than an alert about one Mac.
struct LocalNetworkDenied: Error, Equatable, Sendable {}

/// Finds Macs that are hosting on this network: with Bonjour, at the
/// address each paired Mac was last found at, and at an address someone
/// enters for a Mac that doesn't advertise itself.
///
/// The app looks only while Macs is on screen: it starts when Macs
/// appears, after Welcome and on coming back from the background or from a
/// desktop, and again on Try Again. It stops when Macs goes away.
@MainActor
protocol DiscoveryService: AnyObject {
    /// Starts looking, and reports each change until `stop()`. The first
    /// time, iOS asks for Local Network access (A14).
    ///
    /// Each start also checks every paired Mac at the address it was last
    /// found at, a few at once, with DaylightPairing's
    /// `PairedHostCheck.find(among:host:port:)`, so a Mac that doesn't
    /// advertise itself is found too. A Mac a check finds is reported with
    /// the others, as paired, once its check returns. Checks run once per
    /// start, never on a timer.
    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void)

    /// Stops looking, and cancels the checks still running. Nothing more is
    /// reported.
    func stop()

    /// Asks what answers at `address`, a host name or IP address, for the
    /// Mac hosting there. From then on, that Mac is reported with the others
    /// while looking. Throws `AddressFailure`, `LocalNetworkDenied`, or
    /// `CancellationError` when cancelled.
    func find(at address: String) async throws -> NearbyMac
}
