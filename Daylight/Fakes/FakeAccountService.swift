/// An account that answers as it is told, for previews and tests. It never
/// signs in to a real account or contacts the coordinator.
@MainActor
final class FakeAccountService: AccountService {
    private(set) var isSignedIn: Bool
    /// How Sign in with Apple ends.
    var signInResult: Result<Void, AccountError> = .success(())
    /// How deleting the account ends. The person confirms it on Apple's
    /// sheet unless it's `.cancelled`.
    var deleteResult: Result<AccountDeletion, AccountError> = .success(.deleted)
    /// Where a delete waits while Apple's sheet is open, if the gate holds.
    let appleSheet = Gate()
    /// Where a delete waits for the service's answer, if the gate holds.
    let deleteAnswer = Gate()
    private(set) var hasUnconfirmedDeletion: Bool
    /// What a check of an unconfirmed deletion finds. It's given even if the
    /// person has signed out since the check began, as when both happen at
    /// once.
    var checkResult: AccountDeletion? = .unconfirmed
    /// Where a check waits for the service's answer, if the gate holds.
    let checkAnswer = Gate()
    /// What watching the account's Macs reports at once. Nil reports
    /// nothing, so the list stays loading.
    private(set) var current: AccountMacsUpdate?
    private(set) var isWatching = false
    private(set) var signOutCount = 0
    private(set) var deleteCount = 0
    private(set) var checkCount = 0
    private(set) var retryCount = 0
    private var update: (@MainActor (AccountMacsUpdate) -> Void)?

    init(signedIn: Bool = false, unconfirmedDeletion: Bool = false, macs current: AccountMacsUpdate? = nil) {
        isSignedIn = signedIn
        hasUnconfirmedDeletion = unconfirmedDeletion
        self.current = current
    }

    func signIn() async throws {
        try signInResult.get()
        isSignedIn = true
    }

    func signOut() async {
        signOutCount += 1
        isSignedIn = false
        hasUnconfirmedDeletion = false
    }

    func deleteAccount(confirmed: @escaping @MainActor () -> Void) async throws -> AccountDeletion {
        deleteCount += 1
        await appleSheet.pass()
        if deleteResult == .failure(.cancelled) { throw AccountError.cancelled }
        confirmed()
        hasUnconfirmedDeletion = true
        await deleteAnswer.pass()
        switch deleteResult {
        case .success(let found):
            settle(found)
            return found
        case .failure(let error):
            hasUnconfirmedDeletion = false
            if error == .notSignedIn { isSignedIn = false }
            throw error
        }
    }

    func checkDeletion() async -> AccountDeletion? {
        guard hasUnconfirmedDeletion else { return nil }
        checkCount += 1
        await checkAnswer.pass()
        if let checkResult { settle(checkResult) }
        return checkResult
    }

    /// What's remembered once a deletion or a check has found `found`.
    private func settle(_ found: AccountDeletion) {
        hasUnconfirmedDeletion = found == .unconfirmed
        if found == .deleted { isSignedIn = false }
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
