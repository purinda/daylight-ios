import Testing
@testable import Daylight

/// The optional account (D2, sections 4.6 and 4.7). Account problems never
/// block Macs on this network, and signing out keeps pairings.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AccountTests {
    private let studio = SampleMacs.studio
    private let air = SampleMacs.air

    @Test func signingInListsTheAccountsOtherMacs() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir],
                              accountMacs: .macs([SampleMacs.onAccount(studio), SampleMacs.onAccount(air)]))
        harness.model.becameActive()
        #expect(!harness.account.isWatching)

        await harness.model.signIn()
        #expect(harness.model.account == .signedIn)
        #expect(harness.account.isWatching)
        #expect(harness.model.macs.account == .macs([.air(.online)], footnote: .overTheInternet))
        #expect(!harness.model.isSigningIn)
    }

    @Test func signingOutKeepsPairingsSoMacsOnThisNetworkStillWork() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir],
                              signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(studio), SampleMacs.onAccount(air)]),
                              waits: [.search])
        harness.model.becameActive()
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.account == .macs([.air(.online)], footnote: .overTheInternet))

        await harness.model.signOut()
        #expect(harness.model.account == .signedOut)
        #expect(harness.account.signOutCount == 1)
        #expect(!harness.account.isWatching)
        #expect(harness.model.pairs == [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        #expect(harness.pairing.pairedMacs == [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        #expect(harness.pairing.forgotten.isEmpty)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
        #expect(harness.model.macs.account == .hidden)
        #expect(harness.model.macs.otherPaired == [.air(.notOnThisNetwork)])
        #expect(harness.model.macs.suggestsSignIn)
    }

    @Test func deletingTheAccountKeepsPairings() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(studio)]))
        harness.model.becameActive()
        await harness.model.deleteAccount()
        #expect(harness.model.account == .signedOut)
        #expect(!harness.account.isSignedIn)
        #expect(!harness.account.isWatching)
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
        #expect(harness.pairing.forgotten.isEmpty)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    @Test func aCancelledDeletionKeepsTheAccount() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteResult = .failure(.cancelled)
        harness.model.becameActive()
        await harness.model.deleteAccount()
        #expect(harness.model.account == .signedIn)
        #expect(harness.account.isWatching)
        #expect(harness.model.accountNotice == nil)

        harness.account.deleteResult = .failure(.failed)
        await harness.model.deleteAccount()
        #expect(harness.model.account == .signedIn)
        #expect(harness.model.accountNotice == .deleteFailed)
        #expect(harness.model.accountAlert == AccountAlert(notice: .deleteFailed, device: .iPhone))
        // The answer is final, so there's nothing to check.
        #expect(harness.model.deletionStage == .idle)
        #expect(harness.account.checkCount == 0)
    }

    /// Nothing was deleted, so everything stays, and Delete Account… works
    /// again at once, even before the alert is answered.
    @Test func confirmingADeletionWithADifferentAppleAccountKeepsTheAccount() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir],
                              signedIn: true, accountMacs: .macs([SampleMacs.onAccount(air)]))
        harness.model.becameActive()
        let macs = harness.model.macs
        harness.account.deleteResult = .failure(.differentAppleAccount)
        await harness.model.deleteAccount()
        #expect(harness.model.accountNotice == .deleteConfirmedWithDifferentAccount)
        #expect(harness.model.account == .signedIn && harness.account.isSignedIn)
        #expect(harness.account.isWatching)
        #expect(harness.model.macs == macs)
        #expect(!harness.model.isDeletingAccount)

        harness.account.deleteResult = .success(.deleted)
        await harness.model.deleteAccount()
        #expect(harness.account.deleteCount == 2)
        #expect(harness.model.accountNotice == nil)
        #expect(harness.model.account == .signedOut)
    }

    @Test func signOutDoesNothingWhileTheAccountIsBeingDeleted() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir],
                              signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(studio), SampleMacs.onAccount(air)]))
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.deleteAnswer.untilSomeoneWaits()
        #expect(harness.model.isDeletingAccount)
        let macs = harness.model.macs

        await harness.model.signOut()
        #expect(harness.model.account == .signedIn)
        #expect(harness.model.macs == macs)
        #expect(harness.model.accountNotice == nil)
        #expect(harness.account.signOutCount == 0)
        #expect(harness.account.isWatching)

        harness.account.deleteAnswer.letGo()
        await deleting.value
        #expect(!harness.model.isDeletingAccount)
        #expect(harness.model.account == .signedOut)
        #expect(harness.account.signOutCount == 0)
    }

    @Test func aSecondDeleteDoesNotAskTheAccountServiceAgain() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.deleteAnswer.untilSomeoneWaits()

        await harness.model.deleteAccount()
        #expect(harness.account.deleteCount == 1)
        #expect(harness.model.account == .signedIn)
        #expect(harness.model.isDeletingAccount)

        harness.account.deleteAnswer.letGo()
        await deleting.value
        #expect(harness.account.deleteCount == 1)
        #expect(harness.model.account == .signedOut)
    }

    // MARK: What became of a deletion

    /// "Deleting…" starts as Apple's sheet closes. Until then, Settings only
    /// dims Sign Out and Delete Account….
    @Test func saysItIsDeletingOnceApplesSheetHasConfirmed() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.appleSheet.holds = true
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        #expect(harness.model.deletionStage == .idle)
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.appleSheet.untilSomeoneWaits()
        #expect(harness.model.deletionStage == .confirming && harness.model.isDeletingAccount)

        harness.account.appleSheet.letGo()
        await harness.account.deleteAnswer.untilSomeoneWaits()
        #expect(harness.model.deletionStage == .deleting && harness.model.isDeletingAccount)
        #expect(harness.model.account == .signedIn)

        harness.account.deleteAnswer.letGo()
        await deleting.value
        #expect(harness.model.deletionStage == .idle && !harness.model.isDeletingAccount)
        #expect(harness.model.account == .signedOut)
        #expect(harness.model.accountAlert == nil)
    }

    @Test func aCancelledDeletionNeverSaysItIsDeleting() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.appleSheet.holds = true
        harness.account.deleteResult = .failure(.cancelled)
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.appleSheet.untilSomeoneWaits()
        harness.account.appleSheet.letGo()
        await deleting.value
        #expect(harness.model.deletionStage == .idle)
        #expect(harness.model.account == .signedIn && harness.model.accountAlert == nil)
    }

    /// The account is there after 75 seconds, so it wasn't deleted (5e).
    @Test func anAccountThatIsStillThereCanBeDeletedAgain() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteResult = .success(.stillThere)
        harness.model.becameActive()
        await harness.model.deleteAccount()
        #expect(harness.model.accountNotice == .accountStillThere)
        #expect(harness.model.deletionStage == .idle)
        #expect(harness.model.account == .signedIn && harness.account.isWatching)

        harness.account.deleteResult = .success(.deleted)
        await harness.model.deleteAccount()
        #expect(harness.model.account == .signedOut && harness.model.accountNotice == nil)
    }

    /// The service can't be reached after 75 seconds: an alert says so (5b),
    /// and then Settings does (5c).
    @Test func anUnconfirmedDeletionKeepsTheSessionAndSaysSo() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([SampleMacs.onAccount(air)]))
        harness.account.deleteResult = .success(.unconfirmed)
        harness.model.becameActive()
        await harness.model.deleteAccount()
        #expect(harness.model.accountNotice == .deleteUnconfirmed)
        #expect(harness.model.deletionStage == .unconfirmed && !harness.model.isDeletingAccount)
        #expect(harness.model.account == .signedIn && harness.account.isWatching)

        harness.model.dismissAccountAlert(AccountAlert(notice: .deleteUnconfirmed, device: .iPhone))
        #expect(harness.model.accountAlert == nil)
        #expect(harness.model.deletionStage == .unconfirmed)
    }

    /// The service's 401 to the deletion (5f). On Your Account then shows
    /// that the session has expired.
    @Test func aDeletionByADeviceThatIsNoLongerSignedInAsksToSignInAgain() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(air)]))
        harness.account.deleteResult = .failure(.notSignedIn)
        harness.model.becameActive()
        await harness.model.deleteAccount()
        #expect(harness.model.accountNotice == .deleteNotSignedIn)
        #expect(harness.model.account == .expired && harness.model.macs.account == .expired)
        #expect(!harness.account.isWatching)
        #expect(harness.model.deletionStage == .idle)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        await harness.model.signIn()
        #expect(harness.model.account == .signedIn && harness.account.isWatching)
    }

    /// The session ended while Settings was asking, so there's nothing to
    /// confirm on Apple's sheet.
    @Test func deletingWithAnExpiredSessionAsksToSignInAgain() async {
        let harness = Harness(signedIn: true, accountMacs: .expired)
        harness.model.becameActive()
        #expect(harness.model.account == .expired)
        await harness.model.deleteAccount()
        #expect(harness.model.accountNotice == .deleteNotSignedIn)
        #expect(harness.model.account == .expired && harness.account.deleteCount == 0)
    }

    /// Once the session has passed its own expiry date, it can't tell
    /// whether the account is gone.
    @Test func aSessionThatExpiresDuringADeletionShowsTodaysMessageOnly() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteResult = .success(.sessionExpired)
        harness.model.becameActive()
        await harness.model.deleteAccount()
        #expect(harness.model.account == .expired && harness.model.macs.account == .expired)
        #expect(harness.model.accountNotice == nil)
        #expect(harness.model.deletionStage == .idle)
    }

    @Test func aCancelledSignInChangesNothing() async {
        let harness = Harness()
        harness.account.signInResult = .failure(.cancelled)
        harness.model.becameActive()
        await harness.model.signIn()
        #expect(harness.model.account == .signedOut)
        #expect(harness.model.accountNotice == nil)
        #expect(!harness.account.isWatching)
    }

    @Test func aFailedSignInIsReportedUntilDismissed() async {
        let harness = Harness()
        harness.account.signInResult = .failure(.failed)
        harness.model.becameActive()
        await harness.model.signIn()
        #expect(harness.model.account == .signedOut)
        #expect(harness.model.accountNotice == .signInFailed)
        #expect(harness.model.accountAlert == AccountAlert(notice: .signInFailed, device: .iPhone))
        harness.model.dismissAccountAlert(AccountAlert(notice: .signInFailed, device: .iPhone))
        #expect(harness.model.accountNotice == nil && harness.model.accountAlert == nil)
    }

    @Test func anExpiredSessionAsksToSignInAgainAndKeepsMacsOnThisNetwork() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(studio)]))
        harness.model.becameActive()
        harness.account.report(.expired)
        #expect(harness.model.account == .expired)
        #expect(!harness.account.isWatching)
        #expect(harness.model.macs.account == .expired)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        // Sign in with Apple, under On Your Account.
        harness.account.report(.macs([SampleMacs.onAccount(studio)]))
        await harness.model.signIn()
        #expect(harness.model.account == .signedIn)
        #expect(harness.account.isWatching)
        #expect(harness.model.macs.account == .hidden)
    }

    @Test func tryAgainAsksForTheAccountsMacsAgain() {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir],
                              signedIn: true, accountMacs: .unavailable)
        harness.model.becameActive()
        #expect(harness.model.macs.account == .unavailable(retrying: false))
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        harness.model.retryAccountMacs()
        #expect(harness.account.retryCount == 1)
        #expect(harness.model.macs.account == .unavailable(retrying: true))
        harness.model.retryAccountMacs()
        #expect(harness.account.retryCount == 1)

        harness.account.report(.macs([SampleMacs.onAccount(air)]))
        #expect(harness.model.macs.account == .macs([.air(.online)], footnote: .overTheInternet))
    }

    @Test func watchesTheAccountOnlyWhileActive() {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        #expect(!harness.account.isWatching)
        harness.model.becameActive()
        #expect(harness.account.isWatching)
        harness.model.movedToBackground()
        #expect(!harness.account.isWatching)
    }

    @Test func saysWhatDidNotWorkInTheApprovedWords() {
        let signIn = AccountAlert(notice: .signInFailed, device: .iPhone)
        #expect(signIn.title == "Couldn’t sign in")
        #expect(signIn.message
            == "Check your internet connection, then try again. Macs on this network still work.")
        let delete = AccountAlert(notice: .deleteFailed, device: .iPhone)
        #expect(delete.title == "Couldn’t delete your account")
        #expect(delete.message == "Check your internet connection, then try again.")
        let different = AccountAlert(notice: .deleteConfirmedWithDifferentAccount, device: .iPhone)
        #expect(different.title == "Couldn’t delete your account")
        #expect(different.message == "You confirmed with a different Apple Account, so nothing was deleted. To delete your Daylight account, confirm with the Apple Account you used to sign in to Daylight on this iPhone.")
        #expect(AccountAlert(notice: .deleteConfirmedWithDifferentAccount, device: .iPad).message.hasSuffix("on this iPad."))

        let unconfirmed = AccountAlert(notice: .deleteUnconfirmed, device: .iPhone)
        #expect(unconfirmed.title == "Couldn’t confirm your account was deleted")
        #expect(unconfirmed.message == "The connection was lost before Daylight got an answer, so your account may already be deleted. Daylight will check again the next time it’s open and online.")
        let stillThere = AccountAlert(notice: .accountStillThere, device: .iPhone)
        #expect(stillThere.title == "Couldn’t delete your account")
        #expect(stillThere.message == "The connection was lost before your account could be deleted. To try again, choose Delete Account… in Daylight Settings.")
        let notSignedIn = AccountAlert(notice: .deleteNotSignedIn, device: .iPhone)
        #expect(notSignedIn.title == "Couldn’t delete your account")
        #expect(notSignedIn.message == "This iPhone is no longer signed in. If you already deleted your account on another device, there’s nothing more to do. Otherwise, sign in again, then delete it.")
        #expect(AccountAlert(notice: .deleteNotSignedIn, device: .iPad).message.hasPrefix("This iPad is no longer signed in."))
        let deleted = AccountAlert(notice: .accountDeleted, device: .iPhone)
        #expect(deleted.title == "Your account was deleted")
        #expect(deleted.message
            == "This iPhone is signed out. Pairings stay, so Macs on the same Wi‑Fi still work.")
        #expect(AccountAlert(notice: .accountDeleted, device: .iPad).message.hasPrefix("This iPad is signed out."))
    }
}
