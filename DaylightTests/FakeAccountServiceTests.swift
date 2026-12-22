import Testing
@testable import Daylight

/// The stand-in account does what `AccountService` promises about deleting,
/// so tests and scenarios on it show what the real one will do.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FakeAccountServiceTests {
    @Test func saysWhenAppleSheetHasConfirmedAndRemembersTheDeletionFromThen() async throws {
        let account = FakeAccountService(signedIn: true)
        account.appleSheet.holds = true
        account.deleteAnswer.holds = true
        var isConfirmed = false
        let deleting = Task { try await account.deleteAccount { isConfirmed = true } }
        await account.appleSheet.untilSomeoneWaits()
        #expect(!isConfirmed && !account.hasUnconfirmedDeletion)

        account.appleSheet.letGo()
        await account.deleteAnswer.untilSomeoneWaits()
        #expect(isConfirmed && account.hasUnconfirmedDeletion)

        account.deleteAnswer.letGo()
        #expect(try await deleting.value == .deleted)
        #expect(!account.hasUnconfirmedDeletion && !account.isSignedIn)
    }

    @Test(arguments: [AccountDeletion.deleted, .stillThere, .unconfirmed, .sessionExpired])
    func remembersOnlyAnUnconfirmedDeletion(_ found: AccountDeletion) async throws {
        let account = FakeAccountService(signedIn: true)
        account.deleteResult = .success(found)
        #expect(try await account.deleteAccount {} == found)
        #expect(account.hasUnconfirmedDeletion == (found == .unconfirmed))
        #expect(account.isSignedIn == (found != .deleted))

        let checked = FakeAccountService(signedIn: true, unconfirmedDeletion: true)
        checked.checkResult = found
        #expect(await checked.checkDeletion() == found)
        #expect(checked.hasUnconfirmedDeletion == (found == .unconfirmed))
        #expect(checked.isSignedIn == (found != .deleted))
    }

    @Test(arguments: [AccountError.cancelled, .differentAppleAccount, .notSignedIn, .failed])
    func leavesNothingToConfirmWhenNothingWasDeleted(_ error: AccountError) async {
        let account = FakeAccountService(signedIn: true)
        account.deleteResult = .failure(error)
        var isConfirmed = false
        await #expect(throws: error) { try await account.deleteAccount { isConfirmed = true } }
        #expect(isConfirmed == (error != .cancelled))
        #expect(!account.hasUnconfirmedDeletion)
        #expect(account.isSignedIn == (error != .notSignedIn))
    }

    @Test func signingOutForgetsAnUnconfirmedDeletion() async {
        let account = FakeAccountService(signedIn: true, unconfirmedDeletion: true)
        await account.signOut()
        #expect(!account.hasUnconfirmedDeletion)
        #expect(await account.checkDeletion() == nil)
        #expect(account.checkCount == 0)
    }
}
