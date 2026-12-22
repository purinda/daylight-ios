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

/// Where deleting the account has got to, which Settings says.
enum DeletionStage: Equatable, Sendable {
    /// Nothing is being deleted, and no deletion is unconfirmed.
    case idle
    /// Delete was tapped, and Apple's sheet asks the person to confirm.
    case confirming
    /// The person confirmed, and the account is being deleted, or Daylight
    /// is checking whether it was.
    case deleting
    /// A deletion was sent, and nobody knows yet whether the account is
    /// gone.
    case unconfirmed
}

/// What an alert tells the person about their account: that an action
/// didn't work, or what became of a deletion.
enum AccountNotice: Equatable, Sendable {
    case signInFailed
    /// The deletion couldn't be sent, or was refused.
    case deleteFailed
    /// Deleting the account was confirmed with a different Apple Account.
    case deleteConfirmedWithDifferentAccount
    /// The account's service says this device is no longer signed in.
    case deleteNotSignedIn
    /// The deletion was sent, but the account's service can't be reached to
    /// tell whether the account is gone.
    case deleteUnconfirmed
    /// The answer to the deletion was lost, and the account is still there.
    case accountStillThere
    /// The answer to the deletion was lost, and a later check found the
    /// account gone.
    case accountDeleted
}

/// What the app says about the account, from the design's table (section
/// 4.6). OK is all it offers: a button that didn't work is still there.
struct AccountAlert: Equatable, Sendable {
    let notice: AccountNotice
    let device: DeviceKind

    var title: String {
        switch notice {
        case .signInFailed:
            String(localized: "Couldn’t sign in")
        case .deleteFailed, .deleteConfirmedWithDifferentAccount, .deleteNotSignedIn, .accountStillThere:
            String(localized: "Couldn’t delete your account")
        case .deleteUnconfirmed:
            String(localized: "Couldn’t confirm your account was deleted")
        case .accountDeleted:
            String(localized: "Your account was deleted")
        }
    }

    var message: String {
        switch notice {
        case .signInFailed:
            String(localized: "Check your internet connection, then try again. Macs on this network still work.")
        case .deleteFailed:
            String(localized: "Check your internet connection, then try again.")
        case .deleteConfirmedWithDifferentAccount:
            String(localized: "You confirmed with a different Apple Account, so nothing was deleted. To delete your Daylight account, confirm with the Apple Account you used to sign in to Daylight on this \(device.rawValue).")
        case .deleteNotSignedIn:
            String(localized: "This \(device.rawValue) is no longer signed in. If you already deleted your account on another device, there’s nothing more to do. Otherwise, sign in again, then delete it.")
        case .deleteUnconfirmed:
            String(localized: "The connection was lost before Daylight got an answer, so your account may already be deleted. Daylight will check again the next time it’s open and online.")
        case .accountStillThere:
            String(localized: "The connection was lost before your account could be deleted. To try again, choose Delete Account… in Daylight Settings.")
        case .accountDeleted:
            String(localized: "This \(device.rawValue) is signed out. Pairings stay, so Macs on the same Wi‑Fi still work.")
        }
    }
}
