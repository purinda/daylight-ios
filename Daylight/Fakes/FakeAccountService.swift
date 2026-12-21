/// An account that answers as it is told, for previews and tests. It never
/// signs in to a real account or contacts the coordinator.
@MainActor
final class FakeAccountService: AccountService {
    private(set) var isSignedIn: Bool
    /// How Sign in with Apple ends.
    var signInResult: Result<Void, AccountError> = .success(())
    /// How deleting the account ends.
    var deleteResult: Result<Void, AccountError> = .success(())
    /// Whether a delete waits until `finishDeleting()`, as while the
    /// account's service answers. One waits at a time: a delete that starts
    /// while one waits ends at once.
    var deleteWaits = false
    /// What watching the account's Macs reports at once. Nil reports
    /// nothing, so the list stays loading.
    private(set) var current: AccountMacsUpdate?
    private(set) var isWatching = false
    private(set) var signOutCount = 0
    private(set) var deleteCount = 0
    private(set) var retryCount = 0
    private var update: (@MainActor (AccountMacsUpdate) -> Void)?
    private var waitingDelete: CheckedContinuation<Void, Never>?
    private var whenDeleteWaits: CheckedContinuation<Void, Never>?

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
        deleteCount += 1
        if deleteWaits, waitingDelete == nil {
            await withCheckedContinuation { delete in
                waitingDelete = delete
                whenDeleteWaits?.resume()
                whenDeleteWaits = nil
            }
        }
        try deleteResult.get()
        isSignedIn = false
    }

    /// Returns once a delete is waiting, so a test can act while it runs.
    func untilDeleteWaits() async {
        guard waitingDelete == nil else { return }
        await withCheckedContinuation { whenDeleteWaits = $0 }
    }

    /// Ends the delete that is waiting, with `deleteResult`.
    func finishDeleting() {
        waitingDelete?.resume()
        waitingDelete = nil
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
