import Foundation

/// The four-digit PIN this device shows while pairing. The Mac's owner
/// enters it on the Mac (A4). The pairing service makes it, because
/// DaylightPairing derives the exchange's key from it.
///
/// Its descriptions are redacted, so interpolating a PIN, or anything that
/// holds one, never puts the digits in a log. Show `digits` instead.
struct PIN: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let digits: [Int]

    init(_ digits: [Int]) {
        precondition(digits.count == 4 && digits.allSatisfy { (0...9).contains($0) }, "A PIN is four digits")
        self.digits = digits
    }

    var description: String { "PIN(••••)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [], displayStyle: .struct) }
}

/// Where Pair is, from the first step to the last (section 4.2).
enum PairingStep: Equatable, Sendable {
    /// Enter Address, for a Mac that isn't listed on this network.
    case address(AddressLookup)
    /// Explains pairing, for a Mac found on this network or at an address.
    /// Continue asks for a PIN.
    case start(NearbyMac)
    /// Shows the PIN until the Mac's owner enters it and accepts, or it
    /// expires.
    case pin(PairingRequest)
    /// Pairing didn't finish. An alert over the PIN, which stopped counting
    /// down `at` the failure, says why.
    case failed(PairingRequest, PairingFailure, at: Date)
    /// This device couldn't make a PIN, so nothing was sent to the Mac. An
    /// alert over the first step says so.
    case couldNotStart(NearbyMac)
    /// "Studio Mac is paired", with Connect Now and Done.
    case paired(NearbyMac)

    /// The Mac being paired, once there is one.
    var mac: NearbyMac? {
        switch self {
        case .address: nil
        case .start(let mac), .couldNotStart(let mac), .paired(let mac): mac
        case .pin(let request), .failed(let request, _, _): request.mac
        }
    }
}

/// A request to pair, which the Mac's owner can answer until it expires.
/// The pairing service makes it.
struct PairingRequest: Equatable, Sendable {
    let mac: NearbyMac
    let pin: PIN
    /// When the Mac withdraws the request: "Expires in 1:30" at first.
    let expires: Date
}

/// Where Enter Address is.
enum AddressLookup: Equatable, Sendable {
    case editing
    /// Asking what answers at the address.
    case lookingUp(String)
    /// Nothing answered. An alert says so, and OK returns to editing.
    case noAnswer(String)
}

/// What Pair says when pairing fails, from the design's table (section
/// 4.2). OK returns to Macs, and Try Again starts over with a new PIN.
struct PairingAlert: Equatable, Sendable {
    let mac: NearbyMac
    let failure: PairingFailure
    let device: DeviceKind

    var title: String { String(localized: "Couldn’t pair with \(mac.name)") }

    var message: String {
        let name = mac.name
        switch failure {
        case .declined:
            return String(localized: "\(name) declined the request.")
        case .expired:
            return switch mac.kind {
            case .mac: String(localized: "The PIN expired before \(name) confirmed it. Try again for a new PIN.")
            case .sunshine:
                String(localized: "The PIN expired before it was entered in Sunshine. Try again for a new PIN.")
            }
        case .wrongPIN:
            return switch mac.kind {
            case .mac: String(localized: "The PIN entered on \(name) didn’t match. Try again for a new PIN.")
            case .sunshine: String(localized: "The PIN entered in Sunshine didn’t match. Try again for a new PIN.")
            }
        case .notAnswering:
            return ConnectionAlert.checkOnTheNetwork(name, mac.kind, device)
        case .unverified:
            return String(localized: "\(name) couldn’t be verified. Pair only on a network you trust, such as your home Wi‑Fi.")
        case .busy:
            return String(localized: "\(name) is already pairing with another device. Try again in a moment.")
        case .outdated:
            return String(localized: "Update Daylight on \(name) and this \(device.rawValue), then try again.")
        case .failed:
            return String(localized: "This \(device.rawValue) couldn’t finish pairing. Try again.")
        }
    }
}

/// What Settings says when a paired Mac couldn't be forgotten (section
/// 4.7). The Mac's page stays open, and Try Again forgets it again.
struct ForgetAlert: Equatable, Sendable {
    let mac: MacSummary
    let device: DeviceKind

    var title: String { String(localized: "Couldn’t forget \(mac.name)") }

    var message: String {
        let device = device.rawValue
        return String(localized: "\(mac.name) is still paired with this \(device). Try again, or restart this \(device) if it keeps happening.")
    }
}

/// What Enter Address says when nothing answers at the address.
struct AddressAlert: Equatable, Sendable {
    let address: String

    var title: String { String(localized: "Nothing Found at \(address)") }

    var message: String {
        String(localized: "Check the address. On a Mac, Daylight must be open with Host This Mac turned on. On another computer, Sunshine must be running.")
    }
}
