import DaylightIdentity
import DaylightPairing
import Foundation

/// Pairing with a Mac, as DaylightPairing's `PairingClient` does over the
/// network. Tests use a stand-in.
protocol HostPairing: Sendable {
    /// Pairs with the Mac with host ID `id`, at a host name or IPv4 address,
    /// on its pairing port. See `PairingClient.pair(with:host:port:pin:)`.
    func pair(with id: UUID, host: String, port: UInt16, pin: PairingPIN) async throws(PairingError) -> PairedHost
}

extension PairingClient: HostPairing {}

/// What pairing asks discovery, and tells it. `LiveDiscoveryService`
/// answers.
@MainActor
protocol PairingDiscovery: AnyObject {
    /// Where to reach `mac`, as Macs showed it when someone chose it: the
    /// host name or address it answers at now, and its pairing port. Nil if
    /// it no longer answers.
    func place(of mac: NearbyMac) -> (host: String, port: UInt16)?

    /// Says that this device paired with the Mac of `host`, once the store
    /// keeps the pairing.
    func pairingMade(_ host: PairedHost)

    /// Says that this device's pairing with the Mac with host ID `id` is
    /// gone from the store.
    func pairingRemoved(_ id: UUID)
}

extension LiveDiscoveryService: PairingDiscovery {}

/// Pairs this device with Macs with DaylightPairing, as `PairingService`
/// says, and keeps its pairings in the store discovery checks Macs against.
///
/// A request goes where discovery found the Mac, and pairs only with that
/// Mac: if another host answers there, its owner isn't asked, and pairing
/// fails as when nothing answers. Discovery hears of each pairing made or
/// removed in the same turn as the store changes, so Macs lists the Mac as
/// paired, or not, from then on.
@MainActor
final class LivePairingService: PairingService {
    let nameOnMacs: String

    private let client: any HostPairing
    private let store: any PairedHostStore
    private let discovery: any PairingDiscovery
    private let pins: @MainActor () throws(PairingError) -> PairingPIN
    private let now: @MainActor () -> Date
    /// The requests made and not sent yet, each with the PIN it shows.
    private var unsent: [(request: PairingRequest, pin: PairingPIN)] = []

    /// Pairs as `identity`, the identity of the pairings `store` keeps.
    convenience init(identity: DeviceIdentity, store: any PairedHostStore, discovery: any PairingDiscovery) {
        self.init(client: PairingClient(identity: identity), store: store, discovery: discovery,
                  nameOnMacs: identity.nameOnMac)
    }

    /// Pairs with `client`, showing PINs from `pins`.
    init(client: any HostPairing, store: any PairedHostStore, discovery: any PairingDiscovery, nameOnMacs: String,
         pins: @escaping @MainActor () throws(PairingError) -> PairingPIN = { () throws(PairingError) in
             try PairingPIN.random()
         },
         now: @escaping @MainActor () -> Date = { Date() }) {
        self.client = client
        self.store = store
        self.discovery = discovery
        self.nameOnMacs = nameOnMacs
        self.pins = pins
        self.now = now
    }

    var pairedMacs: [PairedMac] {
        store.pairedHosts.map { PairedMac(id: MacID(host: $0.hostID), name: $0.name) }
    }

    func begin(with mac: NearbyMac) throws -> PairingRequest {
        let pin: PairingPIN
        do throws(PairingError) { pin = try pins() } catch { throw PairingFailure.failed }
        let now = now()
        // A request that expired unsent can never be sent.
        unsent.removeAll { $0.request.expires <= now }
        let request = PairingRequest(mac: mac, pin: PIN(pin.digits.compactMap(\.wholeNumberValue)),
                                     expires: now.addingTimeInterval(PairingClient.approvalWindow.timeInterval))
        unsent.append((request, pin))
        return request
    }

    func pair(_ request: PairingRequest) async throws -> PairedMac {
        // Only a request this service made is sent, once, and before it
        // expires.
        guard let index = unsent.firstIndex(where: { $0.request == request }) else { throw PairingFailure.failed }
        let pin = unsent.remove(at: index).pin
        guard now() < request.expires else { throw PairingFailure.expired }
        let mac = request.mac
        guard let id = mac.id.hostID else { throw PairingFailure.notAnswering }
        let place = discovery.place(of: mac) ?? (host: mac.hostName, port: PairingClient.port)
        let host: PairedHost
        do throws(PairingError) {
            host = try await client.pair(with: id, host: place.host, port: place.port, pin: pin)
        } catch {
            throw Self.failure(error)
        }
        // The Mac has saved the pairing, so this device keeps it too, even
        // if the task was cancelled meanwhile, so the two agree.
        do { try store.save(host) } catch { throw PairingFailure.failed }
        discovery.pairingMade(host)
        return PairedMac(id: MacID(host: host.hostID), name: host.name)
    }

    func forget(_ mac: MacID) throws {
        guard let id = mac.hostID, store.pairedHosts.contains(where: { $0.hostID == id }) else { return }
        // A pairing that can't be removed stays, so discovery isn't told.
        try store.remove(id)
        discovery.pairingRemoved(id)
    }

    /// What pairing throws when DaylightPairing fails with `error`, as
    /// `PairingFailure` says.
    static func failure(_ error: PairingError) -> any Error {
        switch error {
        case .noHost, .unreachable: PairingFailure.notAnswering
        case .declined: PairingFailure.declined
        case .expired: PairingFailure.expired
        case .busy: PairingFailure.busy
        case .wrongPIN: PairingFailure.wrongPIN
        case .unverified: PairingFailure.unverified
        case .failed: PairingFailure.failed
        case .localNetworkDenied: LocalNetworkDenied()
        case .cancelled: CancellationError()
        }
    }
}
