import DaylightPairing
import Foundation

/// Finds Macs hosting on this network with DaylightPairing, as
/// `DiscoveryService` says: with Bonjour, at the address each paired Mac was
/// last found at, and at addresses someone enters.
///
/// A host is listed once a check against this device's pairings says what it
/// is: a paired Mac, once it proves it over a connection pinned to its
/// certificate, or else a host to pair with, under the ID and name it claims.
/// Computers running Sunshine or another GameStream host are listed among
/// the Macs (D6): each has its `kind`. A host that claims a
/// paired Mac's ID without proving it is never listed as a Mac, and is
/// reported apart from them: see `claims`.
///
/// Each host Bonjour finds is checked once it resolves, and again if it
/// moves, staying listed where it was until then. A host Bonjour loses is
/// dropped at once, and its check cancelled.
/// Bonjour's checks and the rounds' run a few at once, in turn.
///
/// What looking found stays across `stop()` and the next `start(_:)`, as
/// Macs goes on showing it, until that start's round has checked it again:
/// the round looks again where each host Bonjour had found answered, as well
/// as for each paired Mac and at each entered address, and drops what it
/// doesn't find, unless Bonjour finds it again.
///
/// Pairing says when it makes or removes a pairing, with `pairingMade(_:)`
/// and `pairingRemoved(_:)`, and asks where a Mac answered, with
/// `place(of:)`.
@MainActor
final class LiveDiscoveryService: DiscoveryService {
    /// How many checks run at once, Bonjour's and the rounds' together.
    static let checksAtOnce = 4

    private let checks: any HostChecking
    private let store: any PairedHostStore
    private let browser: any HostBrowsing
    private let paths: any NetworkPathMonitoring
    private let limit: CheckLimit

    private var update: (@MainActor (DiscoveryUpdate) -> Void)?
    private(set) var isLooking = false
    /// What was last reported since looking started, if anything was.
    private var reported: Report?
    /// Where each computer in `claims` answered, as of the last change, so
    /// it stays the one that stands for its paired Mac.
    private var claimedAt: [MacID: Place] = [:]

    /// Reads Bonjour's events while looking.
    private var browsing: Task<Void, Never>?
    private var search = HostSearch()
    /// Whether Bonjour last said that Local Network access is denied.
    private var accessDenied = false
    /// The hosts Bonjour lists, in its order, with what each one's check
    /// found.
    private var bonjour: [BonjourHost] = []

    /// What rounds and entered addresses found: what the last round found,
    /// with what the round under way has found so far.
    private var found: [Finding] = []
    /// The addresses entered, which each round checks again.
    private var entered: [Place] = []
    /// What the round under way has found.
    private var foundThisRound: Set<Target> = []
    /// The latest round of checks.
    private(set) var round: Task<Void, Never>?
    /// How many rounds have started.
    private(set) var rounds = 0
    /// The path the network last reported while looking.
    private var path: NetworkPath?

    /// How many pairings pairing has made, so a check can tell which were
    /// made while it ran.
    private var pairingsMade = 0
    /// When each Mac was last paired, by host ID, as `pairingsMade` counts.
    private var madeAt: [UUID: Int] = [:]

    init(checks: any HostChecking, store: any PairedHostStore, browser: any HostBrowsing = BonjourBrowser(),
         paths: any NetworkPathMonitoring = SystemNetworkPaths(),
         checksAtOnce: Int = LiveDiscoveryService.checksAtOnce) {
        self.checks = checks
        self.store = store
        self.browser = browser
        self.paths = paths
        limit = CheckLimit(checksAtOnce)
    }

    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void) {
        stop()
        self.update = update
        isLooking = true
        reported = nil
        let carried = carryBonjourFindings()
        report()
        browse()
        paths.start { [weak self] path in self?.networkChanged(to: path) }
        startRound(alsoChecking: carried)
    }

    func stop() {
        guard isLooking else { return }
        isLooking = false
        update = nil
        browsing?.cancel()
        browsing = nil
        for index in bonjour.indices {
            bonjour[index].check?.cancel()
            bonjour[index].check = nil
        }
        round?.cancel()
        paths.stop()
        path = nil
    }

    func find(at address: String) async throws -> NearbyMac {
        let place = Place(host: address, port: PairingClient.port)
        let since = pairingsMade
        let checked: CheckedComputer
        do throws(HostCheckError) {
            checked = try await checks.check(among: store.pairedHosts, host: place.host, port: place.port)
        } catch .localNetworkDenied {
            throw LocalNetworkDenied()
        } catch .cancelled {
            throw CancellationError()
        } catch {
            // Nothing answered as a host there, the address doesn't lead
            // straight to one, or this device couldn't make its TLS identity.
            throw AddressFailure.noAnswer
        }
        try Task.checkCancellation()
        let sighting = record(checked, at: place, since: since)
        // A host that claims a paired Mac's ID without proving it is not
        // found, as when nothing answers: pairing would go straight on with
        // it, and never say that it couldn't be verified.
        guard !claimsAPairedMac(sighting) else { throw AddressFailure.noAnswer }
        // Reported with the others from now on, and checked again each round.
        if !entered.contains(place) { entered.append(place) }
        keep(sighting, for: .place(place))
        report()
        return sighting.mac
    }

    /// Reports `host`, a Mac this device has just paired with, as paired
    /// where it paired, since pairing proved it there. If the pairing took
    /// the place of another with the same ID, what proved that one only
    /// claims the ID now. Pairing calls it once it has saved the pairing.
    func pairingMade(_ host: PairedHost) {
        pairingsMade += 1
        madeAt[host.hostID] = pairingsMade
        let place = Place(host.address)
        let id = MacID(host: host.hostID)
        func proved(_ sighting: Sighting) -> Sighting {
            guard sighting.id == id else { return sighting }
            if sighting.place == place {
                return Sighting(place: place, result: .paired(host), kind: store.kind(of: host.hostID))
            }
            guard case .paired(let other) = sighting.result, other.pairID != host.pairID else { return sighting }
            return Sighting(place: sighting.place, result: .unpaired(HostClaim(id: other.hostID, name: other.name)),
                            kind: sighting.kind)
        }
        for index in bonjour.indices { bonjour[index].sighting = bonjour[index].sighting.map(proved) }
        for index in found.indices { found[index].sighting = proved(found[index].sighting) }
        report()
    }

    /// Reports the Mac with host ID `id`, whose pairing this device has
    /// removed, as one to pair with. Pairing calls it once it has removed
    /// the pairing.
    func pairingRemoved(_ id: UUID) {
        func unpaired(_ sighting: Sighting) -> Sighting {
            guard case .paired(let host) = sighting.result, host.hostID == id else { return sighting }
            return Sighting(place: sighting.place, result: .unpaired(HostClaim(id: id, name: host.name)),
                            kind: sighting.kind)
        }
        for index in bonjour.indices { bonjour[index].sighting = bonjour[index].sighting.map(unpaired) }
        for index in found.indices { found[index].sighting = unpaired(found[index].sighting) }
        report()
    }

    /// Where to reach `mac`, as Macs showed it when someone chose it, for
    /// pairing to reach it there: the host name or address it answered at,
    /// and its pairing port.
    ///
    /// A Mac to pair with that has moved since is followed by its ID. One
    /// that claims a paired Mac's ID isn't, since whatever has that ID
    /// elsewhere, even the Mac itself, may not be the computer they chose.
    /// Nil if `mac` can't be found so.
    func place(of mac: NearbyMac) -> (host: String, port: UInt16)? {
        let known = (listed + claims + sightings).filter { $0.id == mac.id }
        var chosen = known.first { $0.place.host == mac.hostName }
        if chosen == nil, let id = mac.id.hostID, pairing(id) == nil { chosen = known.first }
        return chosen.map { ($0.place.host, $0.place.port) }
    }

    // MARK: Reporting

    /// What Macs is told: an update, with the computers in `unverified`.
    private struct Report: Equatable {
        static let nothing = Report(update: .found([]), unverified: [])

        let update: DiscoveryUpdate
        let unverified: [UnverifiedMac]
    }

    /// What looking has found, as Macs shows it.
    private var latest: Report {
        Report(update: accessDenied ? .localNetworkDenied : .found(listed.map(\.mac)), unverified: unverified)
    }

    var unverified: [UnverifiedMac] {
        accessDenied ? [] : claims.map(\.unverified)
    }

    /// Everything that answered, however it was found.
    private var sightings: [Sighting] {
        bonjour.compactMap(\.sighting) + found.map(\.sighting)
    }

    /// What looking has found, each Mac once. A host that claims a paired
    /// Mac's ID without proving it is left out: it would show the Mac twice,
    /// and could be taken for it.
    private var listed: [Sighting] {
        Sighting.oncePerMac(sightings.filter { !claimsAPairedMac($0) })
    }

    /// The computers that claim a paired Mac's ID without proving it, one
    /// for each such Mac that hasn't proved itself anywhere on this network.
    ///
    /// When more than one computer claims the same Mac's ID, or one is found
    /// in two ways, the first found stands for them until it no longer
    /// answers there with that claim. None has proved anything, so nothing
    /// says which to prefer, and a later one can't take the place of the one
    /// someone is reading about or pairing with. The wrong one can't pair by
    /// itself: it needs the PIN, which someone enters on the computer.
    private var claims: [Sighting] {
        let sightings = sightings
        let proved = Set(sightings.filter(\.isPaired).map(\.id))
        let claims = sightings.filter { claimsAPairedMac($0) && !proved.contains($0.id) }
        let first = claims.filter { claimedAt[$0.id] == $0.place }
        return Sighting.oncePerMac(first + claims)
    }

    /// Whether `sighting` is a host that claims a paired Mac's ID without
    /// proving it.
    private func claimsAPairedMac(_ sighting: Sighting) -> Bool {
        guard case .unpaired(let claim) = sighting.result else { return false }
        return pairing(claim.id) != nil
    }

    /// Reports what looking has found, if it changed since the last report.
    /// Finding nothing is worth saying only once something was reported, or
    /// once Bonjour says that Local Network access is allowed, which ends any
    /// denial Macs shows.
    private func report(accessAllowed: Bool = false) {
        claimedAt = Dictionary(uniqueKeysWithValues: claims.map { ($0.id, $0.place) })
        guard isLooking, let update else { return }
        let latest = latest
        guard latest != reported, reported != nil || accessAllowed || latest != .nothing else { return }
        reported = latest
        update(latest.update)
    }

    // MARK: Results

    private func pairing(_ id: UUID) -> PairedHost? {
        store.pairedHosts.first { $0.hostID == id }
    }

    /// A check's result as it stands now, for what answered at `place`, when
    /// `pairingsMade` was `since` as the check started. This device's
    /// pairings may have changed while it ran. A Mac paired since, where it
    /// answered, is paired, as pairing proved it there. Otherwise a Mac that
    /// proved a pairing since removed or replaced only claims its ID now.
    private func standing(_ result: CheckedHost, at place: Place, since: Int) -> CheckedHost {
        let claim: HostClaim
        switch result {
        case .paired(let host):
            guard pairing(host.hostID)?.pairID != host.pairID else { return result }
            claim = HostClaim(id: host.hostID, name: host.name)
        case .unpaired(let claimed):
            claim = claimed
        }
        guard let made = madeAt[claim.id], made > since, let now = pairing(claim.id),
              Place(now.address) == place else { return .unpaired(claim) }
        return .paired(now)
    }

    /// What answered at `place`, as it stands now: see
    /// `standing(_:at:since:)`. A Mac that proved its pairing has the
    /// pairing it proved saved, so its name and address follow it. If that
    /// can't be saved, the Mac is still listed as it proved, and the next
    /// check that finds it saves it.
    private func record(_ checked: CheckedComputer, at place: Place, since: Int) -> Sighting {
        let result = standing(checked.host, at: place, since: since)
        if case .paired(let host) = result, pairing(host.hostID) != host { try? store.save(host) }
        return Sighting(place: place, result: result, kind: checked.kind)
    }

    // MARK: Bonjour

    private struct BonjourHost {
        var host: DiscoveredHost
        /// What answered where Bonjour found the host, once its check has
        /// returned: nil until then, and if nothing answered as a host.
        var sighting: Sighting?
        var check: Task<Void, Never>?

        func isAt(_ other: DiscoveredHost) -> Bool {
            host.id == other.id && host.host == other.host && host.port == other.port
        }
    }

    private func browse() {
        let events = browser.events()
        browsing = Task { @MainActor [weak self] in
            do {
                for try await event in events {
                    guard !Task.isCancelled else { return }
                    self?.handle(event)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.browsingFailed(error)
            }
        }
    }

    private func handle(_ event: BonjourEvent) {
        switch event {
        case .denied: accessDenied = true
        case .ready: accessDenied = false
        default: break
        }
        search.apply(event)
        followSearch()
        report(accessAllowed: event == .ready)
    }

    /// Bonjour stopped, so the hosts it found are gone until the next start.
    private func browsingFailed(_ error: any Error) {
        if error as? DiscoveryError == .denied { accessDenied = true }
        search = HostSearch()
        followSearch()
        report()
    }

    /// Keeps the hosts in line with Bonjour's search: checks each host it
    /// finds, and again each that moves, and drops each it loses,
    /// cancelling its check. A host that moves stays listed where it
    /// answered until its check where it moved returns, as a round keeps
    /// what it hasn't checked yet.
    private func followSearch() {
        var following: [BonjourHost] = []
        for host in search.hosts {
            if let index = bonjour.firstIndex(where: { $0.host.id == host.id }) {
                var known = bonjour.remove(at: index)
                if known.isAt(host) {
                    known.host = host
                    following.append(known)
                    continue
                }
                known.check?.cancel()
                following.append(BonjourHost(host: host, sighting: known.sighting, check: startChecking(host)))
                continue
            }
            following.append(BonjourHost(host: host, check: startChecking(host)))
        }
        for lost in bonjour { lost.check?.cancel() }
        bonjour = following
    }

    private func startChecking(_ host: DiscoveredHost) -> Task<Void, Never> {
        Task { @MainActor [weak self] in await self?.checkBonjourHost(host) }
    }

    private func checkBonjourHost(_ host: DiscoveredHost) async {
        await limit.run {
            let since = pairingsMade
            let checked: CheckedComputer?
            do throws(HostCheckError) {
                checked = try await checks.check(among: store.pairedHosts, host: host.host, port: host.port)
            } catch {
                // Nothing answered as a host there, or this device can't
                // look. Bonjour says itself if access is denied.
                checked = nil
            }
            guard !Task.isCancelled, let index = bonjour.firstIndex(where: { $0.isAt(host) }) else { return }
            let place = Place(host: host.host, port: host.port)
            bonjour[index].check = nil
            bonjour[index].sighting = checked.map { record($0, at: place, since: since) }
            report()
        }
    }

    /// Moves what Bonjour found into what the rounds found, for this start's
    /// round to check again, and returns where the hosts that aren't paired
    /// Macs answered: the places only that round checks. Each paired Mac's
    /// own check looks where it was found.
    private func carryBonjourFindings() -> [Place] {
        var carried: [Place] = []
        for sighting in bonjour.compactMap(\.sighting) {
            let target: Target
            switch sighting.result {
            case .paired(let host): target = .pairing(host.hostID)
            case .unpaired: target = .place(sighting.place)
            }
            guard !found.contains(where: { $0.target == target }) else { continue }
            found.append(Finding(target: target, sighting: sighting))
            if case .place(let place) = target, !entered.contains(place) { carried.append(place) }
        }
        bonjour = []
        search = HostSearch()
        return carried
    }

    // MARK: Rounds

    /// What a round checks: a paired Mac where it was last found, or a place.
    private enum Target: Hashable, Sendable {
        case pairing(UUID)
        case place(Place)
    }

    private struct Finding {
        let target: Target
        var sighting: Sighting
    }

    private func networkChanged(to path: NetworkPath) {
        guard isLooking else { return }
        let previous = self.path
        self.path = path
        if path.shouldCheckAgain(after: previous) { startRound() }
    }

    /// Starts a round, cancelling the last one if it's still running. It
    /// checks each paired Mac where it was last found, each entered address,
    /// and `carried`.
    private func startRound(alsoChecking carried: [Place] = []) {
        round?.cancel()
        rounds += 1
        foundThisRound = []
        let targets = store.pairedHosts.map { Target.pairing($0.hostID) } + (entered + carried).map(Target.place)
        round = Task { @MainActor [weak self] in await self?.run(targets) }
    }

    private func run(_ targets: [Target]) async {
        await withTaskGroup(of: Void.self) { group in
            for target in targets {
                group.addTask { await self.checkTarget(target) }
            }
        }
        // The round ends once its last check has returned. A cancelled
        // round changes nothing more.
        guard !Task.isCancelled else { return }
        endRound(checked: Set(targets))
    }

    private func checkTarget(_ target: Target) async {
        await limit.run {
            let since = pairingsMade
            let found: (checked: CheckedComputer, place: Place)?
            switch target {
            case .pairing(let id):
                guard let stored = pairing(id) else { return }
                do throws(HostCheckError) {
                    let host = try await checks.find(stored)
                    found = (CheckedComputer(host: .paired(host), kind: store.kind(of: id)), Place(host.address))
                } catch {
                    found = nil
                }
            case .place(let place):
                do throws(HostCheckError) {
                    found = (try await checks.check(among: store.pairedHosts, host: place.host, port: place.port), place)
                } catch {
                    found = nil
                }
            }
            guard !Task.isCancelled, let found else { return }
            foundThisRound.insert(target)
            keep(record(found.checked, at: found.place, since: since), for: target)
            report()
        }
    }

    /// Keeps what was found for `target`, in place of what was found before.
    private func keep(_ sighting: Sighting, for target: Target) {
        if let index = found.firstIndex(where: { $0.target == target }) {
            found[index].sighting = sighting
        } else {
            found.append(Finding(target: target, sighting: sighting))
        }
    }

    /// Ends a round that checked `checked`: what it didn't find is dropped,
    /// as is what was carried from before the start that it didn't check.
    /// Only addresses entered while it ran stay, for the next round.
    private func endRound(checked: Set<Target>) {
        found.removeAll { finding in
            guard !foundThisRound.contains(finding.target) else { return false }
            guard case .place(let place) = finding.target else { return true }
            return checked.contains(finding.target) || !entered.contains(place)
        }
        report()
    }
}
