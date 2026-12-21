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

/// Finds Macs that are hosting on this network, with Bonjour, or at an
/// address for a Mac that doesn't advertise itself.
@MainActor
protocol DiscoveryService: AnyObject {
    /// Starts looking, and reports each change until `stop()`. The first
    /// time, iOS asks for Local Network access (A14).
    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void)

    /// Stops looking. Nothing more is reported.
    func stop()

    /// Asks what answers at `address`, a host name or IP address, for the
    /// Mac hosting there. From then on, that Mac is reported with the others
    /// while looking. Throws `AddressFailure`, or `CancellationError` when
    /// cancelled.
    func find(at address: String) async throws -> NearbyMac
}
