/// Why an account action didn't work.
enum AccountError: Error, Equatable, Sendable {
    /// The person closed the Sign in with Apple sheet.
    case cancelled
    /// The person confirmed deleting the account with an Apple Account other
    /// than the one this device is signed in with, so nothing was deleted.
    case differentAppleAccount
    /// The account's service says that this device is no longer signed in, as
    /// when the account was deleted on another device. The session is
    /// forgotten here too.
    case notSignedIn
    /// The account couldn't be reached, or refused the request.
    case failed
}

/// What became of an account whose deletion was sent.
enum AccountDeletion: Equatable, Sendable {
    /// The account is gone, on every device, and so is the session here.
    case deleted
    /// The deletion didn't happen, and won't any more. This device is still
    /// signed in.
    case stillThere
    /// The account's service can't be reached, so nobody knows whether the
    /// account is gone. `hasUnconfirmedDeletion` stays true.
    case unconfirmed
    /// The session has expired in the meantime, so it can't tell any more
    /// whether the account is gone. This device keeps the expired session.
    case sessionExpired
}

/// A change in the Macs on the account.
enum AccountMacsUpdate: Equatable, Sendable {
    case macs([AccountMac])
    /// The list can't be loaded, for now.
    case unavailable
    /// The account session ended at the coordinator.
    case expired
}

/// The optional account that adds connections from anywhere (D2): Sign in
/// with Apple, the session and the Macs on the account.
@MainActor
protocol AccountService: AnyObject {
    /// Whether this device holds an account session.
    var isSignedIn: Bool { get }

    /// Runs Sign in with Apple and keeps the session. Throws
    /// `AccountError.cancelled` when the person closes the sheet.
    func signIn() async throws

    /// Ends the session on this device and at the coordinator, and forgets
    /// an unconfirmed deletion with it.
    func signOut() async

    /// Deletes the account for every device, after the person confirms with
    /// Sign in with Apple. Calls `confirmed` when they have, as Apple's sheet
    /// closes. Until what became of the deletion is known, which can take
    /// over a minute if the answer is lost, `hasUnconfirmedDeletion` is true,
    /// from before it's sent.
    ///
    /// Throws when this deleted nothing, and then nothing is left to confirm:
    /// `AccountError.cancelled` when the person closes the sheet,
    /// `AccountError.differentAppleAccount` when they confirm with another
    /// Apple Account, `AccountError.notSignedIn` when the session has ended,
    /// and `AccountError.failed` when the deletion couldn't be sent or was
    /// refused. The session stays after each but `notSignedIn`.
    func deleteAccount(confirmed: @escaping @MainActor () -> Void) async throws -> AccountDeletion

    /// Whether a deletion was sent from this device and nobody knows yet what
    /// became of it. This is remembered with the session, even when the app
    /// is closed, until `checkDeletion()` finds out or the person signs out.
    var hasUnconfirmedDeletion: Bool { get }

    /// Finds out what became of an unconfirmed deletion by checking the
    /// session, which ends with its account. One that was sent moments ago
    /// may still be going on, so this can take over a minute. Nil if there is
    /// none to find out about, or the person signed out meanwhile.
    func checkDeletion() async -> AccountDeletion?

    /// Starts reporting the Macs on the account, and each change, until
    /// `stopWatchingMacs()` or the session expires.
    func watchMacs(_ update: @escaping @MainActor (AccountMacsUpdate) -> Void)

    func stopWatchingMacs()

    /// Asks again for the list after it was unavailable.
    func retryMacs()
}
