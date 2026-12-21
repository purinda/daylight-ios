/// Discovery that reports what it is told, for previews and tests. It never
/// looks at a real network.
@MainActor
final class FakeDiscoveryService: DiscoveryService {
    /// What Bonjour finds, which a start reports at once. Nil reports
    /// nothing, so the app keeps looking.
    private(set) var current: DiscoveryUpdate?
    /// The Macs that answer at addresses, which don't advertise themselves.
    var macsAtAddresses: [String: NearbyMac]
    /// Macs that answer at the address they were last found at, which each
    /// start checks. Bonjour doesn't find them.
    var macsAtRememberedAddresses: [NearbyMac] = []
    /// Whether a lookup at an address waits until cancelled.
    var lookupWaits = false
    /// Whether the checks at remembered addresses wait until cancelled.
    var checksWait = false
    /// The pairings a Mac proves itself against, as the real service checks
    /// each host against this device's pairings.
    private let pairing: FakePairingService
    private(set) var isLooking = false
    private(set) var startCount = 0
    private(set) var lookups: [String] = []
    /// The latest round of checks at remembered addresses.
    private(set) var checks: Task<Void, Never>?
    /// How many rounds of checks have started, one per start and one per
    /// network change that may bring a Mac within reach.
    private(set) var checkRounds = 0
    /// The paired Macs the last round found.
    private var foundAtRememberedAddresses: [NearbyMac] = []
    /// The path the network last reported while looking.
    private var path: NetworkPath?
    private var update: (@MainActor (DiscoveryUpdate) -> Void)?

    init(_ current: DiscoveryUpdate? = nil, macsAtAddresses: [String: NearbyMac] = [:],
         pairing: FakePairingService) {
        self.current = current
        self.macsAtAddresses = macsAtAddresses
        self.pairing = pairing
    }

    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void) {
        self.update = update
        isLooking = true
        startCount += 1
        foundAtRememberedAddresses = []
        path = nil
        if let latest { update(latest) }
        startChecks()
    }

    func stop() {
        checks?.cancel()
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
        return checked(mac)
    }

    /// Reports a change on the network, as Bonjour would while looking.
    func report(_ change: DiscoveryUpdate) {
        current = change
        if let latest { update?(latest) }
    }

    /// Reports this device's network as `path`, as `NWPathMonitor` would
    /// while looking, and checks remembered addresses again if the change
    /// may bring a Mac within reach.
    func networkChanged(to path: NetworkPath) {
        guard isLooking else { return }
        let previous = self.path
        self.path = path
        if path.shouldCheckAgain(after: previous) { startChecks() }
    }

    /// Starts a round of checks, cancelling the last one if it's running.
    private func startChecks() {
        checks?.cancel()
        checkRounds += 1
        checks = Task { [weak self] in await self?.checkRememberedAddresses() }
    }

    /// Lists the paired Macs that prove themselves at their remembered
    /// addresses, once the checks return, in place of those the last round
    /// found.
    private func checkRememberedAddresses() async {
        do {
            if checksWait { try await suspendUntilCancelled() }
        } catch {
            return
        }
        let found = macsAtRememberedAddresses.map(checked).filter(\.isPaired)
        guard !Task.isCancelled, found != foundAtRememberedAddresses else { return }
        foundAtRememberedAddresses = found
        // Nothing found at all, once something was, is a change too.
        update?(latest ?? .found([]))
    }

    /// What looking has found: what Bonjour finds, with the paired Macs
    /// found at their remembered addresses. A Mac found both ways is
    /// reported once, as it proved itself.
    private var latest: DiscoveryUpdate? {
        let remembered = foundAtRememberedAddresses
        switch current {
        case .localNetworkDenied:
            return current
        case nil:
            return remembered.isEmpty ? nil : .found(remembered)
        case .found(let macs):
            let bonjour = macs.map(checked).filter { mac in
                mac.isPaired || !remembered.contains { $0.id == mac.id }
            }
            return .found(bonjour + remembered.filter { mac in !bonjour.contains { $0.id == mac.id } })
        }
    }

    /// A Mac as the service reports it: paired only once it proves it.
    private func checked(_ mac: NearbyMac) -> NearbyMac {
        var mac = mac
        mac.isPaired = pairing.proves(mac.id)
        return mac
    }
}
