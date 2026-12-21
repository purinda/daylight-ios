/// A change in what the app can see on this network.
enum DiscoveryUpdate: Equatable, Sendable {
    /// The Macs hosting on this network now.
    case found([NearbyMac])
    /// iOS denied Local Network access, so the app can't look.
    case localNetworkDenied
}

/// Finds Macs that are hosting on this network, with Bonjour.
@MainActor
protocol DiscoveryService: AnyObject {
    /// Starts looking, and reports each change until `stop()`. The first
    /// time, iOS asks for Local Network access (A14).
    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void)

    /// Stops looking. Nothing more is reported.
    func stop()
}
