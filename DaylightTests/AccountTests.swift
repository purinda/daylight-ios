import Testing
@testable import Daylight

/// The optional account (D2, sections 4.6 and 4.7). Account problems never
/// block Macs on this network, and signing out keeps pairings.
@MainActor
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
        #expect(harness.model.accountProblem == nil)

        harness.account.deleteResult = .failure(.failed)
        await harness.model.deleteAccount()
        #expect(harness.model.account == .signedIn)
        #expect(harness.model.accountProblem == .deleteFailed)
        #expect(harness.model.accountAlert == AccountAlert(problem: .deleteFailed, device: .iPhone))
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
        #expect(harness.model.accountProblem == .deleteConfirmedWithDifferentAccount)
        #expect(harness.model.account == .signedIn && harness.account.isSignedIn)
        #expect(harness.account.isWatching)
        #expect(harness.model.macs == macs)
        #expect(!harness.model.isDeletingAccount)

        harness.account.deleteResult = .success(.deleted)
        await harness.model.deleteAccount()
        #expect(harness.account.deleteCount == 2)
        #expect(harness.model.accountProblem == nil)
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
        #expect(harness.model.accountProblem == nil)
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

    @Test func aCancelledSignInChangesNothing() async {
        let harness = Harness()
        harness.account.signInResult = .failure(.cancelled)
        harness.model.becameActive()
        await harness.model.signIn()
        #expect(harness.model.account == .signedOut)
        #expect(harness.model.accountProblem == nil)
        #expect(!harness.account.isWatching)
    }

    @Test func aFailedSignInIsReportedUntilDismissed() async {
        let harness = Harness()
        harness.account.signInResult = .failure(.failed)
        harness.model.becameActive()
        await harness.model.signIn()
        #expect(harness.model.account == .signedOut)
        #expect(harness.model.accountProblem == .signInFailed)
        #expect(harness.model.accountAlert == AccountAlert(problem: .signInFailed, device: .iPhone))
        harness.model.dismissAccountAlert()
        #expect(harness.model.accountProblem == nil && harness.model.accountAlert == nil)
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
        let signIn = AccountAlert(problem: .signInFailed, device: .iPhone)
        #expect(signIn.title == "Couldn’t sign in")
        #expect(signIn.message
            == "Check your internet connection, then try again. Macs on this network still work.")
        let delete = AccountAlert(problem: .deleteFailed, device: .iPhone)
        #expect(delete.title == "Couldn’t delete your account")
        #expect(delete.message == "Check your internet connection, then try again.")
        let different = AccountAlert(problem: .deleteConfirmedWithDifferentAccount, device: .iPhone)
        #expect(different.title == "Couldn’t delete your account")
        #expect(different.message == "You confirmed with a different Apple Account, so nothing was deleted. To delete your Daylight account, confirm with the Apple Account you used to sign in to Daylight on this iPhone.")
        #expect(AccountAlert(problem: .deleteConfirmedWithDifferentAccount, device: .iPad).message.hasSuffix("on this iPad."))
    }
}
