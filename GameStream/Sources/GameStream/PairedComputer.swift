import Foundation

/// A GameStream computer this device has paired with, as the app keeps it.
/// It holds this device's key for that computer, so it belongs in the
/// Keychain.
public struct PairedComputer: Codable, Equatable, Sendable, Identifiable {
    /// The computer's own ID, which it gives wherever it's found.
    public let id: UUID
    /// The computer's name when it last proved who it is.
    public internal(set) var name: String
    /// The host name or address it last answered at.
    public internal(set) var host: String
    /// Its port for requests that need no pairing. Its others follow from
    /// it, or it says what they are.
    public internal(set) var port: UInt16
    /// The IPv4 address that last answered.
    public internal(set) var lastIPv4: String?

    /// The certificate the computer proved it holds the key of, in DER.
    public let certificate: Data
    let credentials: ClientCredentials

    /// Tells this pairing from any other, with the same computer too.
    public var pairingID: Data { withUnsafeBytes(of: credentials.id.uuid) { Data($0) } }

    /// This pairing, with the name and address a check found.
    public func updated(name: String, host: String, port: UInt16, lastIPv4: String?) -> PairedComputer {
        var updated = self
        updated.name = name
        updated.host = host
        updated.port = port
        updated.lastIPv4 = lastIPv4
        return updated
    }
}

/// Never prints the key.
extension PairedComputer: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "PairedComputer(\(id))" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [], displayStyle: .struct) }
}
