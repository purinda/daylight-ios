import Foundation

/// A Mac's pairing identity. A Mac has the same identity whether it is
/// found on this network, listed on the account or paired with this
/// device, which is how a Mac on both lists is shown once (A15).
struct MacID: Hashable, Sendable, CustomStringConvertible {
    let rawValue: String

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    var description: String { rawValue }
}

/// A Mac hosting on this network.
struct NearbyMac: Identifiable, Hashable, Sendable {
    let id: MacID
    var name: String
    /// The Mac's local host name, such as studio.local.
    var hostName: String
    /// Whether the Mac proved, over a connection pinned to the certificate
    /// this device paired with, that it's that paired Mac. Only then is it
    /// listed as paired. A host that claims a paired Mac's ID without
    /// proving it, such as a Mac that removed this device, isn't listed at
    /// all, nor found at an address someone enters, and the paired Mac
    /// stays not found, as when nothing answers. Once this device forgets
    /// the Mac, the host is one to pair with, like any other: until a
    /// design for a Mac that removed this device is approved, forgetting it
    /// and pairing again is the way back.
    var isPaired = false
}

/// A Mac this device is paired with.
struct PairedMac: Identifiable, Hashable, Sendable {
    let id: MacID
    var name: String
}

/// A Mac on the signed-in account.
struct AccountMac: Identifiable, Hashable, Sendable {
    let id: MacID
    var name: String
    /// Whether the Mac is hosting, so it can be reached over the internet.
    var isOnline: Bool
}

/// What a screen shows to name a Mac, such as Pair, Connecting or an alert.
struct MacSummary: Hashable, Sendable {
    let id: MacID
    var name: String
    /// The Mac's local host name, when it is on this network.
    var hostName: String?
}

/// The kind of device the app runs on, as the wording names it: "on the
/// same Wi‑Fi as this iPhone".
enum DeviceKind: String, Sendable {
    case iPhone
    case iPad
}

extension Duration {
    /// The duration in seconds, for dates.
    var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
