import Foundation

extension MacID {
    /// A Mac's identity from its host ID: the UUID it gives in its
    /// `/serverinfo`, pairs under and is listed on the account under. Every
    /// live service makes a Mac's identity this way, so a Mac found on this
    /// network, paired with this device and listed on the account is one Mac
    /// (A15).
    init(host id: UUID) {
        self.init(id.uuidString)
    }

    /// The host ID this identity was made from, or nil if it wasn't made
    /// from one.
    var hostID: UUID? {
        UUID(uuidString: rawValue)
    }
}
