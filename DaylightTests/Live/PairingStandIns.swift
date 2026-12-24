import DaylightPairing
import Foundation
@testable import Daylight

/// Pairing that ends as a test says, for the live pairing service's tests.
/// It contacts nothing. As in DaylightPairing, a request whose task is
/// cancelled throws `PairingError.cancelled`.
actor StandInHostPairing: HostPairing {
    /// A request as the Mac received it.
    struct Request: Equatable, Sendable {
        let id: UUID
        let host: String
        let port: UInt16
        /// The digits of the PIN this device shows.
        let pin: String
    }

    /// What a test waits for.
    enum Moment: Sendable {
        /// A request is held at the Mac.
        case held
        /// A held request was cancelled.
        case cancelled
    }

    private struct Waiter {
        let ticket: Int
        let moment: Moment
        let waiter: CheckedContinuation<Void, any Error>
    }

    /// Each request the Mac received, in order.
    private(set) var requests: [Request] = []
    /// What each request ends with: the pairing the Mac makes, or why not.
    private var outcome: Result<PairedHost, PairingError> = .failure(.noHost)
    /// Whether requests wait at the Mac until `release()`, as for its owner.
    private var holding = false
    /// Whether a held request still ends as the Mac says if it's cancelled,
    /// as when the Mac saves the pairing just as the request is cancelled.
    private var answeringWhenCancelled = false
    private var held: (ticket: Int, request: CheckedContinuation<Void, Never>)?
    private var wasCancelled = false
    private var waiting: [Waiter] = []
    private var tickets = 0

    /// Has each request end with the Mac making `host`.
    func pair(as host: PairedHost) {
        outcome = .success(host)
    }

    /// Has each request fail with `error`.
    func fail(with error: PairingError) {
        outcome = .failure(error)
    }

    /// Holds requests at the Mac from now on, until `release()`.
    func hold() {
        holding = true
    }

    /// Has a held request end as the Mac says even if it's cancelled.
    func answerEvenIfCancelled() {
        answeringWhenCancelled = true
    }

    /// Lets a held request end, and those to come.
    func release() {
        holding = false
        held?.request.resume()
        held = nil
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

    func pair(with id: UUID, host: String, port: UInt16, pin: PairingPIN) async throws(PairingError) -> PairedHost {
        guard !Task.isCancelled else { throw .cancelled }
        requests.append(Request(id: id, host: host, port: port, pin: pin.digits))
        if holding {
            tickets += 1
            let ticket = tickets
            await withTaskCancellationHandler {
                await withCheckedContinuation { (request: CheckedContinuation<Void, Never>) in
                    held = (ticket, request)
                    wake()
                }
            } onCancel: {
                Task { await self.cancelHeld(ticket) }
            }
        }
        guard !Task.isCancelled || answeringWhenCancelled else { throw .cancelled }
        return try outcome.get()
    }

    private func cancelHeld(_ ticket: Int) {
        guard let held, held.ticket == ticket else { return }
        self.held = nil
        wasCancelled = true
        held.request.resume()
        wake()
    }

    private func hasCome(_ moment: Moment) -> Bool {
        switch moment {
        case .held: held != nil
        case .cancelled: wasCancelled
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

/// Discovery as pairing sees it, for the live pairing service's tests: it
/// says where each Mac was found, and hears of each pairing made or
/// removed.
@MainActor
final class StandInPairingDiscovery: PairingDiscovery {
    /// Where discovery found each Mac it lists.
    var places: [MacID: (host: String, port: UInt16)] = [:]
    /// Each pairing made that discovery heard of, in order.
    private(set) var made: [PairedHost] = []
    /// The host ID of each pairing removed that discovery heard of, in order.
    private(set) var removed: [UUID] = []
    /// The pairings the store kept as discovery heard of each pairing made
    /// or removed.
    private(set) var keptWhenTold: [[PairedHost]] = []
    private let store: StandInPairings

    init(_ store: StandInPairings) {
        self.store = store
    }

    func place(of mac: NearbyMac) -> (host: String, port: UInt16)? {
        places[mac.id]
    }

    func pairingMade(_ host: PairedHost) {
        made.append(host)
        keptWhenTold.append(store.pairedHosts)
    }

    func pairingRemoved(_ id: UUID) {
        removed.append(id)
        keptWhenTold.append(store.pairedHosts)
    }
}

/// The time as the live pairing service reads it, which a test moves on.
@MainActor
final class StandInClock {
    var now = Date(timeIntervalSince1970: 1_798_000_000)
}

/// The live pairing service on stand-ins, with the made-up Macs of
/// `LiveDiscovery`: nothing here is a real Mac or network.
@MainActor
struct LivePairing {
    /// Studio Mac as discovery lists it, to pair with.
    nonisolated static let studio = NearbyMac(id: MacID(host: LiveDiscovery.studio.id), name: "Studio Mac",
                                              hostName: "studio.local")

    let client = StandInHostPairing()
    let sunshine = StandInSunshine()
    let pairings: StandInPairings
    let discovery: StandInPairingDiscovery
    let clock = StandInClock()
    let service: LivePairingService

    init(pairings: [PairedHost] = [],
         pins: @escaping @MainActor () throws(PairingError) -> PairingPIN = { () throws(PairingError) in
             try PairingPIN.random()
         }) {
        self.pairings = StandInPairings(pairings)
        discovery = StandInPairingDiscovery(self.pairings)
        service = LivePairingService(client: client, sunshine: sunshine, store: self.pairings, discovery: discovery,
                                     nameOnMacs: "Device 1A2B3C4D", pins: pins, now: { [clock] in clock.now })
    }
}
