import Foundation

/// The four-digit PIN this device shows while pairing. The Mac's owner
/// enters it on the Mac (A4).
struct PIN: Equatable, Sendable, CustomStringConvertible {
    let digits: [Int]

    init(_ digits: [Int]) {
        precondition(digits.count == 4 && digits.allSatisfy { (0...9).contains($0) }, "A PIN is four digits")
        self.digits = digits
    }

    /// A PIN from the system's cryptographically secure random source.
    static func random() -> PIN {
        var generator = SystemRandomNumberGenerator()
        return random(using: &generator)
    }

    static func random(using generator: inout some RandomNumberGenerator) -> PIN {
        PIN((0..<4).map { _ in Int.random(in: 0...9, using: &generator) })
    }

    var description: String { digits.map(String.init).joined() }
}

/// Where Pair is, from the first step to the last.
enum PairingStep: Equatable, Sendable {
    /// Explains pairing and asks for this device's name on the Mac.
    /// Continue needs the Mac found on this network.
    case start(MacSummary, search: PairingSearch)
    /// Shows the PIN until the Mac's owner enters it and accepts, or it
    /// expires.
    case pin(MacSummary, PIN, expires: Date)
    /// "Studio Mac is paired", with Connect Now and Done.
    case paired(MacSummary)
    /// Pairing didn't finish.
    case failed(MacSummary, PairingFailure)

    /// The Mac being paired.
    var mac: MacSummary {
        switch self {
        case .start(let mac, _), .pin(let mac, _, _), .paired(let mac), .failed(let mac, _): mac
        }
    }
}

/// Whether Pair has found the Mac on this network.
enum PairingSearch: Equatable, Sendable {
    case looking
    /// "Found Studio Mac on this network."
    case found(NearbyMac)
    /// Not found in the search time: this device may be on another network,
    /// or the Mac doesn't advertise itself.
    case notFound
}
