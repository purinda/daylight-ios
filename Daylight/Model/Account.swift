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

/// An account action that didn't work, for Settings to explain.
enum AccountProblem: Equatable, Sendable {
    case signInFailed
    case deleteFailed
}
