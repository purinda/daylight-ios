/// An account that answers as it is told, for previews and tests. It never
/// signs in to a real account or contacts the coordinator.
@MainActor
final class FakeAccountService: AccountService {
    private(set) var isSignedIn: Bool
    /// How Sign in with Apple ends.
    var signInResult: Result<Void, AccountError> = .success(())
    /// How deleting the account ends.
    var deleteResult: Result<Void, AccountError> = .success(())
    /// What watching the account's Macs reports at once. Nil reports
    /// nothing, so the list stays loading.
    private(set) var current: AccountMacsUpdate?
    private(set) var isWatching = false
    private(set) var signOutCount = 0
    private(set) var retryCount = 0
    private var update: (@MainActor (AccountMacsUpdate) -> Void)?

    init(signedIn: Bool = false, macs current: AccountMacsUpdate? = nil) {
        isSignedIn = signedIn
        self.current = current
    }

    func signIn() async throws {
        try signInResult.get()
        isSignedIn = true
    }

    func signOut() async {
        signOutCount += 1
        isSignedIn = false
    }

    func deleteAccount() async throws {
        try deleteResult.get()
        isSignedIn = false
    }

    func watchMacs(_ update: @escaping @MainActor (AccountMacsUpdate) -> Void) {
        self.update = update
        isWatching = true
        if let current { update(current) }
    }

    func stopWatchingMacs() {
        update = nil
        isWatching = false
    }

    func retryMacs() {
        retryCount += 1
    }

    /// Reports a change, as the account's directory would while watched.
    func report(_ change: AccountMacsUpdate) {
        current = change
        update?(change)
    }
}
