/// Discovery that reports what it is told, for previews and tests. It never
/// looks at a real network.
@MainActor
final class FakeDiscoveryService: DiscoveryService {
    /// What a start reports at once: what is on the network now. Nil reports
    /// nothing, so the app keeps looking.
    private(set) var current: DiscoveryUpdate?
    /// The Macs that answer at addresses, which don't advertise themselves.
    var macsAtAddresses: [String: NearbyMac]
    /// Whether a lookup at an address waits until cancelled.
    var lookupWaits = false
    private(set) var isLooking = false
    private(set) var startCount = 0
    private(set) var lookups: [String] = []
    private var update: (@MainActor (DiscoveryUpdate) -> Void)?

    init(_ current: DiscoveryUpdate? = nil, macsAtAddresses: [String: NearbyMac] = [:]) {
        self.current = current
        self.macsAtAddresses = macsAtAddresses
    }

    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void) {
        self.update = update
        isLooking = true
        startCount += 1
        if let current { update(current) }
    }

    func stop() {
        update = nil
        isLooking = false
    }

    func find(at address: String) async throws -> NearbyMac {
        lookups.append(address)
        if lookupWaits { try await suspendUntilCancelled() }
        guard current != .localNetworkDenied else { throw LocalNetworkDenied() }
        guard let mac = macsAtAddresses[address] else { throw AddressFailure.noAnswer }
        // Reported with the others from now on, as the real service does.
        var macs: [NearbyMac] = []
        if case .found(let found) = current { macs = found }
        if !macs.contains(where: { $0.id == mac.id }) {
            report(.found(macs + [mac]))
        }
        return mac
    }

    /// Reports a change on the network, as Bonjour would while looking.
    func report(_ change: DiscoveryUpdate) {
        current = change
        update?(change)
    }
}
