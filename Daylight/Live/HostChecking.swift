import DaylightPairing

/// The checks discovery runs against this device's pairings, as
/// DaylightPairing's `PairedHostCheck` runs them over the network. Tests use
/// a stand-in.
protocol HostChecking: Sendable {
    /// Looks for the Mac of `host` where this device last reached it. See
    /// `PairedHostCheck.find(_:)`.
    func find(_ host: PairedHost) async throws(HostCheckError) -> PairedHost

    /// Says what answers where Bonjour found a host. See
    /// `PairedHostCheck.check(among:at:)`.
    func check(among hosts: [PairedHost], at discovered: DiscoveredHost) async throws(HostCheckError) -> CheckedHost

    /// Says what answers at a host name or IPv4 address, on a pairing port.
    /// See `PairedHostCheck.check(among:host:port:)`.
    func check(among hosts: [PairedHost], host: String, port: UInt16) async throws(HostCheckError) -> CheckedHost
}

extension PairedHostCheck: HostChecking {}
