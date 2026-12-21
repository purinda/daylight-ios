/// A change in what the app can see on this network.
enum DiscoveryUpdate: Equatable, Sendable {
    /// The Macs hosting on this network now.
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

/// Finds Macs that are hosting on this network, with Bonjour, or at an
/// address for a Mac that doesn't advertise itself.
///
/// The app looks only while Macs is on screen: it starts when Macs
/// appears, after Welcome and on coming back from the background or from a
/// desktop, and again on Try Again. It stops when Macs goes away.
@MainActor
protocol DiscoveryService: AnyObject {
    /// Starts looking, and reports each change until `stop()`. The first
    /// time, iOS asks for Local Network access (A14).
    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void)

    /// Stops looking, and cancels anything it was checking. Nothing more is
    /// reported.
    func stop()

    /// Asks what answers at `address`, a host name or IP address, for the
    /// Mac hosting there. From then on, that Mac is reported with the others
    /// while looking. Throws `AddressFailure`, `LocalNetworkDenied`, or
    /// `CancellationError` when cancelled.
    func find(at address: String) async throws -> NearbyMac
}
