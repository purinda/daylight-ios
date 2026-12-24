/// A change in what the app can see on this network.
enum DiscoveryUpdate: Equatable, Sendable {
    /// The Macs hosting on this network now. A Mac is reported as paired
    /// only once it has proved it over a connection pinned to its
    /// certificate: each Bonjour host is checked against this device's
    /// pairings with DaylightPairing's `PairedHostCheck.check(among:at:)`.
    /// A Mac just paired is reported as paired, since pairing proved it.
    /// Before reporting a Mac a check found, the service saves the pairing
    /// the check returned in place of the stored one, keyed by host ID, so
    /// the Mac's name and address follow it. Each Mac is reported once,
    /// however it was found. A computer that says it's a paired Mac without
    /// proving it is never among them: see `DiscoveryService.unverified`.
    case found([NearbyMac])
    /// iOS denied Local Network access, so the app can't look.
    case localNetworkDenied
}

/// A computer on this network that says it's a Mac this device is paired
/// with, but couldn't prove it. The Mac may have removed this device, or
/// this may be a different computer. Nothing it says is known to be true.
struct UnverifiedMac: Identifiable, Hashable, Sendable {
    /// The ID of the paired Mac it says it is.
    let id: MacID
    /// The name it gives, which may not be the paired Mac's.
    let name: String
    /// The host name or address it answered at.
    let hostName: String
    var kind = ComputerKind.mac
    var port: UInt16 = 47989

    /// The computer as `PairingService.begin(with:)` takes it, for Pair
    /// Again. Only pairing may treat it as a Mac.
    var toPairAgain: NearbyMac { NearbyMac(id: id, name: name, hostName: hostName, kind: kind, port: port) }
}

/// Why no Mac was found at an address.
enum AddressFailure: Error, Equatable, Sendable {
    /// Nothing answered as a Mac that is hosting, or what answered claims a
    /// paired Mac's ID without proving it.
    case noAnswer
}

/// iOS denied Local Network access, so nothing on this network can be
/// reached. Macs explains it, rather than an alert about one Mac.
struct LocalNetworkDenied: Error, Equatable, Sendable {}

/// Finds Macs that are hosting on this network: with Bonjour, at the
/// address each paired Mac was last found at, and at an address someone
/// enters for a Mac that doesn't advertise itself.
///
/// The app looks only while Macs is on screen: it starts when Macs
/// appears, after Welcome and on coming back from the background or from a
/// desktop, and again on Try Again. It stops when Macs goes away.
@MainActor
protocol DiscoveryService: AnyObject {
    /// Starts looking, and reports each change until `stop()`. The first
    /// time, iOS asks for Local Network access (A14).
    ///
    /// Each start also checks every paired Mac at the address it was last
    /// found at, a few at once, so a Mac that doesn't advertise itself is
    /// found too. The checks use DaylightPairing's `PairedHostCheck`:
    /// `find(_:)`, which tries the Mac's last IPv4 address when it doesn't
    /// answer at its address's host, for each paired Mac in a round; and
    /// `check(among:host:port:)`, which says what answers at one host, for
    /// entered addresses and where other hosts answered before.
    ///
    /// The checks run in rounds: one per start, and another whenever this
    /// device's network changes in a way that may bring a Mac within reach,
    /// as when it joins Wi‑Fi, moves to another Wi‑Fi network, or a VPN
    /// connects. Network's `NWPathMonitor`, running while looking, reports
    /// the change, and `NetworkPath.shouldCheckAgain(after:)` decides. Never
    /// on other path updates, and never on a timer. A round's results land
    /// like this:
    /// - A Mac a check finds is reported with the others, as paired, as soon
    ///   as its check returns, without waiting for the round's other checks.
    /// - The paired Macs the round didn't find are dropped when it ends,
    ///   once its last check has returned, so a Mac that no longer answers
    ///   is no longer reported, unless Bonjour still finds it. Until then,
    ///   the Macs already reported stay.
    /// - A newer round cancels a round still running, as `stop()` does. A
    ///   cancelled round changes nothing more: its checks still running
    ///   report nothing, and it drops nothing.
    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void)

    /// The computers that say they're paired Macs without proving it, as of
    /// the latest report. A change here is reported too, with the same Macs
    /// as before if those haven't changed, so read it on each report.
    ///
    /// There is at most one for each paired Mac, and none for a Mac that
    /// has proved itself on this network. If more than one computer says
    /// it's the same Mac, this is the one found first, for as long as it
    /// answers.
    var unverified: [UnverifiedMac] { get }

    /// Stops looking, and cancels the checks still running. Nothing more is
    /// reported.
    func stop()

    /// Asks what answers at `address`, a host name or IP address, for the
    /// Mac hosting there. From then on, that Mac is reported with the others
    /// while looking. A host that claims a paired Mac's ID without proving
    /// it isn't found, as when nothing answers, and `address` isn't checked
    /// again for it. Throws `AddressFailure`, `LocalNetworkDenied`, or
    /// `CancellationError` when cancelled.
    func find(at address: String) async throws -> NearbyMac
}

extension DiscoveryService {
    /// None, for a service that doesn't look for them.
    var unverified: [UnverifiedMac] { [] }
}

/// This device's way onto the network, as far as finding Macs goes:
/// whether it can reach anything, the interfaces it can use, such as
/// Wi‑Fi, cellular or a VPN's tunnel, and the gateways it goes through.
/// From `NWPathMonitor`, it is whether the path's `status` is
/// `.satisfied`, the names of its `availableInterfaces`, and its
/// `gateways`.
struct NetworkPath: Equatable, Sendable {
    var isSatisfied: Bool
    /// The names of the interfaces the path can use, such as "en0".
    var interfaces: Set<String>
    /// The path's gateways, each as text, such as "192.168.1.1". Only
    /// whether they change matters: moving to another Wi‑Fi network keeps
    /// "en0", but its gateways usually differ.
    var gateways: Set<String>

    /// Whether, coming from `previous`, this path may reach a Mac that
    /// `previous` couldn't, so paired Macs are worth checking again at
    /// their remembered addresses: the path has become satisfied, or the
    /// interfaces it can use or its gateways have changed, as when this
    /// device moves to another Wi‑Fi network. Other updates, such as a
    /// change in cost, reach nothing new, and neither does a path that
    /// reaches nothing. With no `previous`, this is the path looking
    /// started on, whose checks are already running.
    func shouldCheckAgain(after previous: NetworkPath?) -> Bool {
        guard isSatisfied, let previous else { return false }
        return !previous.isSatisfied || interfaces != previous.interfaces || gateways != previous.gateways
    }
}
