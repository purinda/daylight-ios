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
    /// Paired Macs whose checks at remembered addresses take their time: in
    /// each round, they return only on `returnChecksThatWait()`, as when a
    /// Mac that doesn't answer has yet to time out. The round's other
    /// checks return at once.
    var checksThatWait: Set<MacID> = []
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
    /// The paired Macs found at their remembered addresses, as reported:
    /// those the last round found, with those the round under way has found
    /// so far.
    private var foundAtRememberedAddresses: [NearbyMac] = []
    /// The rounds waiting on checks in `checksThatWait`, by round.
    private var waitingRounds: [Int: CheckedContinuation<Void, any Error>] = [:]
    /// A test waiting for the latest round to wait on its checks.
    private var whenChecksWait: CheckedContinuation<Void, any Error>?
    /// The path the network last reported while looking.
    private var path: NetworkPath?
    private var update: (@MainActor (DiscoveryUpdate) -> Void)?

    /// Discovery that checks each host against `pairing`'s pairings, and
    /// hears from it when one is removed, as the real service hears from
    /// Pairing.
    init(_ current: DiscoveryUpdate? = nil, macsAtAddresses: [String: NearbyMac] = [:],
         pairing: FakePairingService) {
        self.current = current
        self.macsAtAddresses = macsAtAddresses
        self.pairing = pairing
        pairing.pairingRemoved = { [weak self] in self?.pairingRemoved() }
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

    /// The Macs Bonjour finds that claim a paired Mac's ID and can't prove
    /// it, as those that removed this device can't.
    var unverified: [UnverifiedMac] {
        guard case .found(let macs) = current else { return [] }
        return macs.map(checked).filter(claimsAPairedMac)
            .map { UnverifiedMac(id: $0.id, name: $0.name, hostName: $0.hostName, kind: $0.kind, port: $0.port) }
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
        let answer = checked(mac)
        // A host that claims a paired Mac's ID without proving it isn't
        // found, as when nothing answers, and isn't reported.
        guard !claimsAPairedMac(answer) else { throw AddressFailure.noAnswer }
        // Any other Mac is reported with the others from now on, as the
        // real service does.
        var macs: [NearbyMac] = []
        if case .found(let found) = current { macs = found }
        if !macs.contains(where: { $0.id == mac.id }) {
            report(.found(macs + [mac]))
        }
        return answer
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

    /// Returns once the latest round has reported what its other checks
    /// found and waits on those in `checksThatWait`, so a test can act
    /// meanwhile. Throws `CancellationError` if cancelled first.
    func untilChecksWait() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if waitingRounds[checkRounds] != nil {
                    continuation.resume()
                } else if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    precondition(whenChecksWait == nil, "One test waits for checks at a time.")
                    whenChecksWait = continuation
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.resumeTestWaitingForChecks(throwing: CancellationError()) }
        }
    }

    /// Lets the latest round's checks in `checksThatWait` return. Each finds
    /// its Mac only if the Mac answers by then.
    func returnChecksThatWait() {
        waitingRounds.removeValue(forKey: checkRounds)?.resume()
    }

    /// Reports what looking has found again once this device removes a
    /// pairing, as the real service does: a host that claimed the Mac's ID
    /// is one to pair with from then on.
    private func pairingRemoved() {
        if let latest { update?(latest) }
    }

    /// Starts a round of checks, cancelling the last one if it's running.
    private func startChecks() {
        checks?.cancel()
        checkRounds += 1
        let round = checkRounds
        checks = Task { [weak self] in await self?.checkRememberedAddresses(round: round) }
    }

    /// A round of checks at remembered addresses, as the contract has it: a
    /// paired Mac a check finds is reported as soon as its check returns,
    /// and those the round didn't find are dropped once its last check has
    /// returned. Cancelled, it reports nothing more.
    private func checkRememberedAddresses(round: Int) async {
        let slow = checksThatWait
        var found: [NearbyMac] = []
        // Reports the paired Macs that answer among the checks returning
        // now, unless the round is cancelled.
        func checksReturn(where returning: (NearbyMac) -> Bool) -> Bool {
            for mac in macsAtRememberedAddresses.map(checked) where mac.isPaired && returning(mac) {
                guard !Task.isCancelled else { return false }
                found.append(mac)
                reportFound(mac)
            }
            return !Task.isCancelled
        }
        guard checksReturn(where: { !slow.contains($0.id) }) else { return }
        if !slow.isEmpty {
            do { try await waitOnChecks(round) } catch { return }
            guard checksReturn(where: { slow.contains($0.id) }) else { return }
        }
        // The round ends, and the Macs it didn't find are dropped.
        guard found != foundAtRememberedAddresses else { return }
        foundAtRememberedAddresses = found
        // Nothing found at all, once something was, is a change too.
        update?(latest ?? .found([]))
    }

    /// Reports a paired Mac a check found, with the others, unless it's
    /// reported as it is already.
    private func reportFound(_ mac: NearbyMac) {
        if let index = foundAtRememberedAddresses.firstIndex(where: { $0.id == mac.id }) {
            guard foundAtRememberedAddresses[index] != mac else { return }
            foundAtRememberedAddresses[index] = mac
        } else {
            foundAtRememberedAddresses.append(mac)
        }
        if let latest { update?(latest) }
    }

    /// Waits until `returnChecksThatWait()`, or throws `CancellationError`
    /// once the round is cancelled.
    private func waitOnChecks(_ round: Int) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                guard !Task.isCancelled else { return continuation.resume(throwing: CancellationError()) }
                waitingRounds[round] = continuation
                if round == checkRounds { resumeTestWaitingForChecks() }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.waitingRounds.removeValue(forKey: round)?.resume(throwing: CancellationError())
            }
        }
    }

    private func resumeTestWaitingForChecks(throwing error: (any Error)? = nil) {
        guard let waiter = whenChecksWait else { return }
        whenChecksWait = nil
        if let error { waiter.resume(throwing: error) } else { waiter.resume() }
    }

    /// What looking has found: what Bonjour finds, with the paired Macs
    /// found at their remembered addresses. A Mac found both ways is
    /// reported once, as it proved itself. A host that claims a paired
    /// Mac's ID without proving it is in `unverified` instead.
    private var latest: DiscoveryUpdate? {
        let remembered = foundAtRememberedAddresses
        switch current {
        case .localNetworkDenied:
            return current
        case nil:
            return remembered.isEmpty ? nil : .found(remembered)
        case .found(let macs):
            let bonjour = macs.map(checked).filter { mac in
                !claimsAPairedMac(mac) && (mac.isPaired || !remembered.contains { $0.id == mac.id })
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

    /// Whether `mac`, as checked, claims a paired Mac's ID without proving
    /// it, as a Mac that removed this device does.
    private func claimsAPairedMac(_ mac: NearbyMac) -> Bool {
        !mac.isPaired && pairing.pairedMacs.contains { $0.id == mac.id }
    }
}
