/// Why an account action didn't work.
enum AccountError: Error, Equatable, Sendable {
    /// The person closed the Sign in with Apple sheet.
    case cancelled
    /// The person confirmed deleting the account with an Apple Account other
    /// than the one this device is signed in with, so nothing was deleted.
    case differentAppleAccount
    /// The account couldn't be reached, or refused the request.
    case failed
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

    /// Ends the session on this device and at the coordinator.
    func signOut() async

    /// Deletes the account for every device, after the person confirms with
    /// Sign in with Apple, and ends the session here. Throws
    /// `AccountError.cancelled` when the person closes the sheet, and
    /// `AccountError.differentAppleAccount` when they confirm with another
    /// Apple Account. The account and the session stay after either.
    func deleteAccount() async throws

    /// Starts reporting the Macs on the account, and each change, until
    /// `stopWatchingMacs()` or the session expires.
    func watchMacs(_ update: @escaping @MainActor (AccountMacsUpdate) -> Void)

    func stopWatchingMacs()

    /// Asks again for the list after it was unavailable.
    func retryMacs()
}
