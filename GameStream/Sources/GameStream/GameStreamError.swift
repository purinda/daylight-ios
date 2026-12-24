import dnssd
import Foundation
import Network

/// Why something asked of a GameStream host didn't work. It never carries
/// what the host said, since that could be anything.
public enum GameStreamError: Error, Equatable, Sendable {
    /// Nothing answered: there's no way to the address, nothing listens
    /// there, or the connection was lost.
    case unreachable
    /// No answer came in time.
    case timedOut
    /// Local Network access is off for the app.
    case localNetworkDenied
    /// The task was cancelled.
    case cancelled
    /// The answer isn't one a GameStream host gives.
    case invalidReply
    /// The host refused, with this status.
    case refused(Int)
    /// What answered isn't the computer it should be: it has another ID, or
    /// another certificate.
    case unverified
    /// The host doesn't accept this device, as after it was removed there.
    case notPaired
    /// The PIN entered on the host didn't match.
    case wrongPIN
    /// Nobody entered the PIN in time.
    case pinExpired
    /// The host is pairing with another device.
    case busy
    /// The host turned the request to pair down.
    case declined
    /// It's a Mac, whose Daylight is too old to say so before pairing.
    case daylightMac
    /// This device couldn't make or use its own key.
    case failed
}

extension GameStreamError {
    /// What a network failure means.
    init(_ error: NWError) {
        switch error {
        case .tls: self = .unverified
        case .dns(let code) where code == kDNSServiceErr_PolicyDenied: self = .localNetworkDenied
        default: self = .unreachable
        }
    }

    init(_ error: HostReplyError) {
        switch error {
        case .invalid: self = .invalidReply
        case .refused(401): self = .notPaired
        case .refused(let status): self = .refused(status)
        }
    }
}
