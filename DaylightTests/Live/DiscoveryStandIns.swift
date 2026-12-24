import DaylightPairing
import Foundation
import GameStream
import os
@testable import Daylight

/// Bonjour as a test reports it, for the live discovery service's tests. It
/// never browses.
final class StandInBrowser: HostBrowsing {
    private typealias Search = AsyncThrowingStream<BonjourEvent, any Error>.Continuation

    private let searches = OSAllocatedUnfairLock(initialState: [Search]())

    func events() -> AsyncThrowingStream<BonjourEvent, any Error> {
        let (events, search) = AsyncThrowingStream<BonjourEvent, any Error>.makeStream()
        searches.withLock { $0.append(search) }
        return events
    }

    /// Reports `events` to the latest search, in order.
    func send(_ events: BonjourEvent...) {
        guard let search = searches.withLock({ $0.last }) else { return }
        for event in events { search.yield(event) }
    }

    /// Finds `service` and resolves it to `host`, as Bonjour does for a Mac
    /// that starts hosting.
    func find(_ service: BonjourService, at host: String) {
        send(.found(service), .resolved(service, host: host, port: PairingClient.port, txt: Data([0])))
    }

    /// Ends the latest search with `error`, as when browsing fails.
    func fail(_ error: DiscoveryError) {
        searches.withLock { $0.last }?.finish(throwing: error)
    }
}

/// Checks that answer as a test says, for the live discovery service's
/// tests. They contact nothing. As in DaylightPairing, a check whose task is
/// cancelled throws `HostCheckError.cancelled`.
actor StandInChecks: HostChecking {
    /// A host that answers checks.
    struct Host: Sendable {
        let id: UUID
        let name: String
        /// Whether it proves the pairing this device has with it, as a Mac
        /// that still trusts this device does. One that doesn't only claims
        /// the ID.
        var proves = true
        /// The IPv4 address it answers from, which a check that it passes
        /// keeps with the pairing. Nil leaves the pairing's address as it
        /// was.
        var lastIPv4: String?
        var kind = ComputerKind.mac
    }

    /// What a test waits for.
    enum Moment: Sendable {
        /// Checks have gone to a host name or address this many times.
        case asked(String, times: Int = 1)
        /// A check is held at a host name or address.
        case held(String)
        /// This many checks are held at once, wherever they went.
        case heldInAll(Int)
        /// A check held at a host name or address was cancelled.
        case cancelled(String)
    }

    private struct HeldCheck {
        let ticket: Int
        let host: String
        let check: CheckedContinuation<Void, Never>
    }

    private struct Waiter {
        let ticket: Int
        let moment: Moment
        let waiter: CheckedContinuation<Void, any Error>
    }

    /// What answers at each host name or address.
    private var answering: [String: Host] = [:]
    /// The errors checks throw at host names or addresses, in place of
    /// answering.
    private var failing: [String: HostCheckError] = [:]
    /// The host names and addresses whose checks wait until `release(_:)`,
    /// as checks of a host that doesn't answer wait to time out.
    private var holding: Set<String> = []
    /// The host names and addresses whose held checks still return what
    /// answers there if cancelled, as when a host's reply arrives just as
    /// its check is cancelled.
    private var answeringWhenCancelled: Set<String> = []
    private var held: [HeldCheck] = []
    /// The host names and addresses where held checks were cancelled.
    private var cancelled: [String] = []
    private var waiting: [Waiter] = []
    private var tickets = 0
    /// Each host name or address a check went to, in order.
    private(set) var asked: [String] = []
    /// How many checks are under way.
    private var underWay = 0
    /// The most checks that were under way at once.
    private(set) var mostAtOnce = 0

    /// Has `host` answer at `name`, or nothing if it's nil.
    func answer(at name: String, with host: Host?) {
        answering[name] = host
    }

    /// Has checks at `name` throw `error`.
    func fail(at name: String, with error: HostCheckError) {
        failing[name] = error
    }

    /// Holds checks at `name` from now on, until `release(_:)`.
    func hold(_ name: String) {
        holding.insert(name)
    }

    /// Has held checks at `name` return what answers there even if they're
    /// cancelled.
    func answerEvenIfCancelled(at name: String) {
        answeringWhenCancelled.insert(name)
    }

    /// Lets the checks held at `name` return, and those to come.
    func release(_ name: String) {
        holding.remove(name)
        let returning = held.filter { $0.host == name }
        held.removeAll { $0.host == name }
        for check in returning { check.check.resume() }
    }

    /// Returns once `moment` has come. Throws `CancellationError` if the
    /// waiting task is cancelled first, as by a time limit.
    func until(_ moment: Moment) async throws {
        guard !hasCome(moment) else { return }
        tickets += 1
        let ticket = tickets
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (waiter: CheckedContinuation<Void, any Error>) in
                guard !Task.isCancelled else { return waiter.resume(throwing: CancellationError()) }
                waiting.append(Waiter(ticket: ticket, moment: moment, waiter: waiter))
            }
        } onCancel: {
            Task { await self.stopWaiting(ticket) }
        }
    }

    func find(_ host: PairedHost) async throws(HostCheckError) -> PairedHost {
        let name = host.address.host
        defer { underWay -= 1 }
        try await reach(name)
        guard let answer = answering[name], answer.id == host.hostID, answer.proves else { throw .notFound }
        let address = answer.lastIPv4.map { HostAddress(host: name, port: host.address.port, lastIPv4: $0) }
        return PairedHost(certificate: host.certificate, pairID: host.pairID, hostID: host.hostID, name: answer.name,
                          address: address ?? host.address)
    }

    func check(among hosts: [PairedHost], host name: String, port: UInt16) async throws(HostCheckError)
        -> CheckedComputer {
        defer { underWay -= 1 }
        try await reach(name)
        guard let answer = answering[name] else { throw .notFound }
        guard answer.proves, let pairing = hosts.last(where: { $0.hostID == answer.id }) else {
            return CheckedComputer(host: .unpaired(HostClaim(id: answer.id, name: answer.name)), kind: answer.kind)
        }
        let found = PairedHost(certificate: pairing.certificate, pairID: pairing.pairID, hostID: answer.id,
                               name: answer.name,
                               address: HostAddress(host: name, port: port, lastIPv4: answer.lastIPv4))
        return CheckedComputer(host: .paired(found), kind: answer.kind)
    }

    /// Records a check that goes to `name`, holds it there while `name` is
    /// held, and throws what checks there throw. A check cancelled before it
    /// goes anywhere goes nowhere. The check counts as under way until its
    /// caller returns.
    private func reach(_ name: String) async throws(HostCheckError) {
        underWay += 1
        mostAtOnce = max(mostAtOnce, underWay)
        guard !Task.isCancelled else { throw .cancelled }
        asked.append(name)
        if holding.contains(name) {
            tickets += 1
            let ticket = tickets
            await withTaskCancellationHandler {
                await withCheckedContinuation { (check: CheckedContinuation<Void, Never>) in
                    held.append(HeldCheck(ticket: ticket, host: name, check: check))
                    wake()
                }
            } onCancel: {
                Task { await self.cancelHeld(ticket) }
            }
        }
        wake()
        guard !Task.isCancelled || answeringWhenCancelled.contains(name) else { throw .cancelled }
        if let error = failing[name] { throw error }
    }

    private func cancelHeld(_ ticket: Int) {
        guard let index = held.firstIndex(where: { $0.ticket == ticket }) else { return }
        let check = held.remove(at: index)
        cancelled.append(check.host)
        check.check.resume()
        wake()
    }

    private func hasCome(_ moment: Moment) -> Bool {
        switch moment {
        case .asked(let name, let times): asked.filter { $0 == name }.count >= times
        case .held(let name): held.contains { $0.host == name }
        case .heldInAll(let count): held.count >= count
        case .cancelled(let name): cancelled.contains(name)
        }
    }

    private func wake() {
        let come = waiting.filter { hasCome($0.moment) }
        waiting.removeAll { hasCome($0.moment) }
        for waiter in come { waiter.waiter.resume() }
    }

    private func stopWaiting(_ ticket: Int) {
        guard let index = waiting.firstIndex(where: { $0.ticket == ticket }) else { return }
        waiting.remove(at: index).waiter.resume(throwing: CancellationError())
    }
}

/// This device's pairings, kept in memory for the live services' tests.
@MainActor
final class StandInPairings: PairingStore {
    /// Why the store couldn't save or remove a pairing, as when the Keychain
    /// refuses.
    struct Refused: Error {}

    var pairedHosts: [PairedHost]
    /// The host IDs of the pairings with computers running Sunshine. The
    /// others are with Macs.
    var sunshine: Set<UUID> = []
    /// Each pairing saved, in order.
    private(set) var saved: [PairedHost] = []
    /// The host ID of each pairing removed, in order.
    private(set) var removed: [UUID] = []
    /// Whether saving fails, keeping the pairings as they are.
    var refusesToSave = false
    /// Whether removing fails, keeping the pairings as they are.
    var refusesToRemove = false

    init(_ pairedHosts: [PairedHost]) {
        self.pairedHosts = pairedHosts
    }

    func kind(of id: UUID) -> ComputerKind {
        sunshine.contains(id) ? .sunshine : .mac
    }

    func save(_ computer: PairedComputer) throws {
        try save(PairedHost(computer))
        sunshine.insert(computer.id)
    }

    func save(_ host: PairedHost) throws {
        guard !refusesToSave else { throw Refused() }
        saved.append(host)
        pairedHosts.removeAll { $0.hostID == host.hostID }
        pairedHosts.append(host)
    }

    func remove(_ id: UUID) throws {
        guard !refusesToRemove else { throw Refused() }
        removed.append(id)
        pairedHosts.removeAll { $0.hostID == id }
        sunshine.remove(id)
    }
}

/// The network path, as a test reports it while discovery watches it.
@MainActor
final class StandInPaths: NetworkPathMonitoring {
    private var update: (@MainActor (NetworkPath) -> Void)?

    /// Whether discovery is watching the path.
    var isWatched: Bool { update != nil }

    func start(_ update: @escaping @MainActor (NetworkPath) -> Void) {
        self.update = update
    }

    func stop() {
        update = nil
    }

    /// Reports `path`, as `NWPathMonitor` does while it runs.
    func report(_ path: NetworkPath) {
        update?(path)
    }
}

/// What discovery reported, in order, for a test to wait on.
@MainActor
final class DiscoveryReports {
    private struct Waiter {
        let ticket: Int
        let count: Int
        let waiter: CheckedContinuation<Void, any Error>
    }

    private let pairings: StandInPairings
    private(set) var all: [DiscoveryUpdate] = []
    /// The computers that couldn't be verified, as of each report.
    private(set) var unverified: [[UnverifiedMac]] = []
    /// How many pairings had been saved as each report came.
    private(set) var savedBeforeEach: [Int] = []
    private var waiting: [Waiter] = []
    private var tickets = 0

    init(_ pairings: StandInPairings) {
        self.pairings = pairings
    }

    func receive(_ update: DiscoveryUpdate, unverified: [UnverifiedMac]) {
        all.append(update)
        self.unverified.append(unverified)
        savedBeforeEach.append(pairings.saved.count)
        let come = waiting.filter { $0.count <= all.count }
        waiting.removeAll { $0.count <= all.count }
        for waiter in come { waiter.waiter.resume() }
    }

    /// Returns once there have been `count` reports in all. Throws
    /// `CancellationError` if the waiting task is cancelled first, as by a
    /// time limit.
    func until(_ count: Int) async throws {
        guard all.count < count else { return }
        tickets += 1
        let ticket = tickets
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (waiter: CheckedContinuation<Void, any Error>) in
                guard !Task.isCancelled else { return waiter.resume(throwing: CancellationError()) }
                waiting.append(Waiter(ticket: ticket, count: count, waiter: waiter))
            }
        } onCancel: {
            Task { @MainActor in self.stopWaiting(ticket) }
        }
    }

    private func stopWaiting(_ ticket: Int) {
        guard let index = waiting.firstIndex(where: { $0.ticket == ticket }) else { return }
        waiting.remove(at: index).waiter.resume(throwing: CancellationError())
    }
}

/// The live discovery service on stand-ins, with made-up Macs: nothing here
/// is a real Mac or network.
@MainActor
struct LiveDiscovery {
    nonisolated static let studio = StandInChecks.Host(id: UUID(uuidString: "5A3C0E21-7B4D-4F8A-9C61-2D0E8B7F4A13")!,
                                                       name: "Studio Mac")
    nonisolated static let air = StandInChecks.Host(id: UUID(uuidString: "C8E14B72-3F05-4D9B-A2E6-71B0D5C93F48")!,
                                                    name: "MacBook Air")

    /// This device's pairing with Studio Mac, made at studio.local.
    nonisolated static let pairedStudio = pairing(with: studio, at: "studio.local", pairID: 1)
    /// This device's pairing with MacBook Air, made at its address.
    nonisolated static let pairedAir = pairing(with: air, at: "192.168.1.21", pairID: 2)

    nonisolated static let studioService = BonjourService(name: "Studio Mac", interface: 1)
    nonisolated static let airService = BonjourService(name: "MacBook Air", interface: 1)

    let browser = StandInBrowser()
    let checks = StandInChecks()
    let pairings: StandInPairings
    let paths = StandInPaths()
    let reports: DiscoveryReports
    let service: LiveDiscoveryService

    init(pairings: [PairedHost] = [], checksAtOnce: Int = LiveDiscoveryService.checksAtOnce) {
        self.pairings = StandInPairings(pairings)
        reports = DiscoveryReports(self.pairings)
        service = LiveDiscoveryService(checks: checks, store: self.pairings, browser: browser, paths: paths,
                                       checksAtOnce: checksAtOnce)
    }

    /// This device's pairing with `host`, made at `address`.
    nonisolated static func pairing(with host: StandInChecks.Host, at address: String, pairID: UInt8) -> PairedHost {
        PairedHost(certificate: Data(host.name.utf8), pairID: Data([pairID]), hostID: host.id, name: host.name,
                   address: HostAddress(host: address))
    }

    /// Starts looking, collecting what the service reports.
    func start() {
        service.start { [reports, weak service] update in
            reports.receive(update, unverified: service?.unverified ?? [])
        }
    }

    /// Waits for the latest round of checks to end.
    func roundEnds() async {
        await service.round?.value
    }
}
