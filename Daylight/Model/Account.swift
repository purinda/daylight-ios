import Foundation

/// Whether this device is signed in to connect from anywhere. Signing in
/// is optional: Macs on this network work either way (D2).
enum AccountStatus: Equatable, Sendable {
    case signedOut
    case signedIn
    /// The account session ended at the coordinator, so connecting from
    /// anywhere needs Sign in with Apple again.
    case expired
}

/// The Macs on the account, while signed in.
enum AccountMacs: Equatable, Sendable {
    /// The first list hasn't arrived yet.
    case loading
    case loaded([AccountMac])
    /// The list can't be loaded. `retrying` while Try Again waits for an
    /// answer.
    case unavailable(retrying: Bool)
}

/// An account action that didn't work, for an alert to explain.
enum AccountProblem: Equatable, Sendable {
    case signInFailed
    case deleteFailed
    /// Deleting the account was confirmed with a different Apple Account.
    case deleteConfirmedWithDifferentAccount
}

/// What the app says when an account action didn't work, from the design's
/// table (section 4.6). OK is all it offers: the button that didn't work is
/// still there.
struct AccountAlert: Equatable, Sendable {
    let problem: AccountProblem
    let device: DeviceKind

    var title: String {
        switch problem {
        case .signInFailed: String(localized: "Couldn’t sign in")
        case .deleteFailed, .deleteConfirmedWithDifferentAccount: String(localized: "Couldn’t delete your account")
        }
    }

    var message: String {
        switch problem {
        case .signInFailed:
            String(localized: "Check your internet connection, then try again. Macs on this network still work.")
        case .deleteFailed:
            String(localized: "Check your internet connection, then try again.")
        case .deleteConfirmedWithDifferentAccount:
            String(localized: "You confirmed with a different Apple Account, so nothing was deleted. To delete your Daylight account, confirm with the Apple Account you used to sign in to Daylight on this \(device.rawValue).")
        }
    }
}
