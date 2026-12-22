import Testing
@testable import Daylight

/// A deletion whose answer was lost, so nobody knows whether the account is
/// gone: when Daylight checks, and what it then shows (section 4.7).
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct UnconfirmedDeletionTests {
    private let air = SampleMacs.air
    private static let offline = NetworkPath(isSatisfied: false, interfaces: [], gateways: [])
    private static let cellular = NetworkPath(isSatisfied: true, interfaces: ["pdp_ip0"], gateways: [])

    /// The app, opened with a deletion unconfirmed.
    private func unconfirmed(checkFinds found: AccountDeletion? = .unconfirmed, checkWaits: Bool = false,
                             accountMacs: AccountMacsUpdate = .macs([SampleMacs.onAccount(SampleMacs.air)]),
                             networkPaths: FakeNetworkPaths = FakeNetworkPaths(),
                             seenWelcome: Bool = true) -> Harness {
        let harness = Harness(nearby: .found([SampleMacs.studio]),
                              pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir],
                              signedIn: true, unconfirmedDeletion: true, accountMacs: accountMacs,
                              seenWelcome: seenWelcome, networkPaths: networkPaths)
        harness.account.checkResult = found
        harness.account.checkAnswer.holds = checkWaits
        return harness
    }

    // MARK: Closing or leaving the app

    @Test func aDeletionIsRememberedWhenTheAppIsClosedAndCheckedWhenItOpens() async {
        let closed = Harness(signedIn: true, accountMacs: .macs([]))
        closed.account.deleteAnswer.holds = true
        closed.model.becameActive()
        let deleting = Task { await closed.model.deleteAccount() }
        await closed.account.deleteAnswer.untilSomeoneWaits()

        // Closed before the answer. The account's service keeps the note.
        let reopened = Harness(account: closed.account)
        reopened.account.checkResult = .deleted
        reopened.account.checkAnswer.holds = true
        #expect(reopened.model.deletionStage == .unconfirmed && reopened.model.account == .signedIn)
        #expect(reopened.account.checkCount == 0)

        reopened.model.becameActive()
        await reopened.account.checkAnswer.untilSomeoneWaits()
        // Settings says that nobody knows yet, and Sign Out still works.
        #expect(reopened.model.deletionStage == .unconfirmed && !reopened.model.isDeletingAccount)
        reopened.account.checkAnswer.letGo()
        await reopened.model.deletionCheck?.value
        #expect(reopened.model.accountNotice == .accountDeleted)
        #expect(reopened.model.account == .signedOut)

        closed.account.deleteAnswer.letGo()
        await deleting.value
    }

    @Test func anUnconfirmedDeletionIsStillUnconfirmedWhenTheAppIsClosedAndReopened() async {
        let closed = Harness(signedIn: true, accountMacs: .macs([]))
        closed.account.deleteResult = .success(.unconfirmed)
        closed.model.becameActive()
        await closed.model.deleteAccount()

        let reopened = Harness(account: closed.account)
        #expect(reopened.model.deletionStage == .unconfirmed)
        #expect(reopened.model.accountAlert == nil)
        reopened.model.becameActive()
        await reopened.model.deletionCheck?.value
        #expect(reopened.account.checkCount == 1)
        // Settings says it. The alert that said it isn't repeated.
        #expect(reopened.model.deletionStage == .unconfirmed && reopened.model.accountAlert == nil)
    }

    /// Whoever leaves Daylight during a deletion doesn't see it end.
    @Test func aDeletionThatEndsAfterLeavingSaysSo() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.deleteAnswer.untilSomeoneWaits()
        harness.model.movedToBackground()
        harness.model.becameActive()
        // It's still being deleted, and the deletion itself finds out.
        #expect(harness.model.deletionStage == .deleting && harness.account.checkCount == 0)

        harness.account.deleteAnswer.letGo()
        await deleting.value
        #expect(harness.model.account == .signedOut)
        #expect(harness.model.accountNotice == .accountDeleted)
        #expect(harness.account.checkCount == 0)
    }

    /// Only leaving during the deletion that worked counts.
    @Test func aLaterDeletionThatWasWatchedSaysNothing() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteResult = .success(.stillThere)
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        let first = Task { await harness.model.deleteAccount() }
        await harness.account.deleteAnswer.untilSomeoneWaits()
        harness.model.movedToBackground()
        harness.model.becameActive()
        harness.account.deleteAnswer.letGo()
        await first.value
        #expect(harness.model.accountNotice == .accountStillThere)

        harness.account.deleteResult = .success(.deleted)
        harness.account.deleteAnswer.holds = false
        await harness.model.deleteAccount()
        #expect(harness.model.account == .signedOut && harness.model.accountNotice == nil)
    }

    /// Going to another app while Apple's sheet is open, as for a password,
    /// isn't leaving a deletion.
    @Test func leavingBeforeConfirmingChangesNothing() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.appleSheet.holds = true
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.appleSheet.untilSomeoneWaits()
        harness.model.movedToBackground()
        harness.model.becameActive()
        #expect(harness.model.deletionStage == .confirming)
        harness.account.appleSheet.letGo()
        await deleting.value
        #expect(harness.model.account == .signedOut && harness.model.accountNotice == nil)
    }

    // MARK: What a later check finds

    @Test func aLaterCheckThatFindsTheAccountGoneSignsOutAndSaysSo() async {
        let harness = unconfirmed(checkFinds: .deleted)
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        #expect(harness.model.accountNotice == .accountDeleted)
        #expect(harness.model.account == .signedOut && harness.model.deletionStage == .idle)
        #expect(!harness.account.isWatching && !harness.networkPaths.isWatched)
        // Pairings stay, so Macs on this network still work.
        #expect(harness.model.pairs == [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
        #expect(harness.model.macs.account == .hidden)
    }

    @Test func aLaterCheckThatFindsTheAccountStillThereSaysSo() async {
        let harness = unconfirmed(checkFinds: .stillThere)
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        #expect(harness.model.accountNotice == .accountStillThere)
        #expect(harness.model.account == .signedIn && harness.model.deletionStage == .idle)
        #expect(harness.account.isWatching && !harness.networkPaths.isWatched)

        // There's nothing left to check.
        harness.model.movedToBackground()
        harness.model.becameActive()
        harness.networkPaths.change(to: Self.offline)
        harness.networkPaths.change(to: Self.cellular)
        #expect(harness.model.deletionCheck == nil && harness.account.checkCount == 1)
    }

    /// Past the session's own expiry date, a 401 says nothing about the
    /// account.
    @Test func aSessionThatHasExpiredShowsTodaysMessageAndForgetsTheDeletion() async {
        let harness = unconfirmed(checkFinds: .sessionExpired, accountMacs: .expired)
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        #expect(harness.model.account == .expired && harness.model.macs.account == .expired)
        #expect(harness.model.accountNotice == nil)
        #expect(harness.model.deletionStage == .idle)
        #expect(!harness.networkPaths.isWatched)
    }

    @Test func aDeletionThatNobodyRemembersIsNoLongerUnconfirmed() async {
        let harness = unconfirmed(checkFinds: nil)
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        #expect(harness.model.deletionStage == .idle)
        #expect(harness.model.account == .signedIn && harness.model.accountNotice == nil)
    }

    /// The alert that says nobody knows may still be up when a check finds
    /// out. Answering it leaves the news to be told.
    @Test func newsThatComesUnderAnAlertIsToldAfterIt() async throws {
        let harness = Harness(signedIn: true, accountMacs: .macs([]), networkPaths: FakeNetworkPaths(Self.offline))
        harness.account.deleteResult = .success(.unconfirmed)
        harness.account.checkResult = .deleted
        harness.model.becameActive()
        await harness.model.deleteAccount()
        let first = try #require(harness.model.accountAlert)
        #expect(first.notice == .deleteUnconfirmed)

        harness.networkPaths.change(to: Self.cellular)
        await harness.model.deletionCheck?.value
        harness.model.dismissAccountAlert(first)
        let second = try #require(harness.model.accountAlert)
        #expect(second.notice == .accountDeleted)
        harness.model.dismissAccountAlert(second)
        #expect(harness.model.accountAlert == nil)
    }

    // MARK: When it checks

    @Test func checksEachTimeTheAppBecomesActive() async {
        let harness = unconfirmed()
        #expect(harness.account.checkCount == 0)
        for count in 1...3 {
            harness.model.becameActive()
            await harness.model.deletionCheck?.value
            #expect(harness.account.checkCount == count && harness.model.deletionCheck == nil)
            harness.model.movedToBackground()
            #expect(!harness.networkPaths.isWatched)
            // Another network by the time it opens again needs no check of
            // its own.
            harness.networkPaths.change(to: count == 1 ? Self.offline : Self.cellular)
        }
    }

    @Test func aCheckThatEndsInTheBackgroundLeavesTheNextToWhenTheAppOpens() async {
        let harness = unconfirmed(checkWaits: true)
        harness.model.becameActive()
        await harness.account.checkAnswer.untilSomeoneWaits()
        harness.model.becameActive()
        harness.model.movedToBackground()
        let check = harness.model.deletionCheck
        harness.account.checkAnswer.letGo()
        await check?.value
        #expect(harness.model.deletionCheck == nil && harness.account.checkCount == 1)

        harness.account.checkAnswer.holds = false
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        #expect(harness.account.checkCount == 2)
    }

    @Test func checksWhenTheNetworkComesBack() async {
        let harness = unconfirmed(networkPaths: FakeNetworkPaths(Self.offline))
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        #expect(harness.account.checkCount == 1 && harness.networkPaths.isWatched)

        harness.networkPaths.change(to: Self.cellular)
        await harness.model.deletionCheck?.value
        #expect(harness.account.checkCount == 2)
        // The same path again, and losing it, reach nothing new.
        harness.networkPaths.change(to: Self.cellular)
        #expect(harness.model.deletionCheck == nil)
        harness.networkPaths.change(to: Self.offline)
        #expect(harness.model.deletionCheck == nil)

        harness.account.checkResult = .deleted
        harness.networkPaths.change(to: Self.cellular)
        await harness.model.deletionCheck?.value
        #expect(harness.model.accountNotice == .accountDeleted)
        #expect(!harness.networkPaths.isWatched)
    }

    @Test func checksOnceAtATimeAndAgainIfTheNetworkCameBackMeanwhile() async {
        let harness = unconfirmed(checkWaits: true, networkPaths: FakeNetworkPaths(Self.offline))
        harness.model.becameActive()
        await harness.account.checkAnswer.untilSomeoneWaits()
        harness.model.becameActive()
        harness.networkPaths.change(to: Self.cellular)
        harness.account.report(.expired)
        let first = harness.model.deletionCheck
        for _ in 0..<20 { await Task.yield() }
        #expect(harness.account.checkCount == 1)

        // The first check began offline, so it's worth another.
        harness.account.checkAnswer.letGo()
        await first?.value
        #expect(harness.model.deletionCheck != nil && harness.model.deletionCheck != first)
        await harness.account.checkAnswer.untilSomeoneWaits()
        #expect(harness.account.checkCount == 2)
        harness.account.checkAnswer.letGo()
        await harness.model.deletionCheck?.value
        #expect(harness.model.deletionCheck == nil && harness.account.checkCount == 2)
        #expect(harness.model.deletionStage == .unconfirmed)
    }

    /// The network came back too late for the deletion itself to find out.
    @Test func checksAgainIfTheNetworkCameBackDuringTheDeletion() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]), networkPaths: FakeNetworkPaths(Self.offline))
        harness.account.deleteResult = .success(.unconfirmed)
        harness.account.checkResult = .stillThere
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        #expect(!harness.networkPaths.isWatched)
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.deleteAnswer.untilSomeoneWaits()
        harness.networkPaths.change(to: Self.cellular)
        #expect(harness.model.deletionCheck == nil)

        harness.account.deleteAnswer.letGo()
        await deleting.value
        await harness.model.deletionCheck?.value
        #expect(harness.account.checkCount == 1)
        #expect(harness.model.accountNotice == .accountStillThere && harness.model.deletionStage == .idle)
    }

    /// The network came back during an earlier deletion, which found out.
    @Test func whatHappenedDuringAnEarlierDeletionStartsNoCheck() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]), networkPaths: FakeNetworkPaths(Self.offline))
        harness.account.deleteResult = .success(.stillThere)
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.deleteAnswer.untilSomeoneWaits()
        harness.networkPaths.change(to: Self.cellular)
        harness.account.deleteAnswer.letGo()
        await deleting.value

        harness.account.deleteAnswer.holds = false
        harness.account.deleteResult = .success(.unconfirmed)
        await harness.model.deleteAccount()
        #expect(harness.model.deletionStage == .unconfirmed)
        #expect(harness.model.deletionCheck == nil && harness.account.checkCount == 0)
    }

    @Test func checksOnlyOnceWelcomeHasBeenSeen() async {
        let harness = unconfirmed(checkFinds: .deleted, seenWelcome: false)
        harness.model.becameActive()
        #expect(harness.model.deletionCheck == nil && !harness.networkPaths.isWatched)
        harness.model.finishWelcome()
        await harness.model.deletionCheck?.value
        #expect(harness.model.accountNotice == .accountDeleted)
    }

    @Test func checksNothingWhenNoDeletionIsUnconfirmed() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]), networkPaths: FakeNetworkPaths(Self.offline))
        harness.model.becameActive()
        harness.networkPaths.change(to: Self.cellular)
        #expect(harness.model.deletionCheck == nil && harness.account.checkCount == 0)
        #expect(!harness.networkPaths.isWatched)
    }

    // MARK: Signing out

    @Test func signingOutForgetsAnUnconfirmedDeletion() async {
        let harness = unconfirmed()
        harness.model.becameActive()
        await harness.model.deletionCheck?.value

        await harness.model.signOut()
        #expect(harness.model.account == .signedOut && harness.model.deletionStage == .idle)
        #expect(harness.account.signOutCount == 1 && !harness.networkPaths.isWatched)
        harness.model.movedToBackground()
        harness.model.becameActive()
        #expect(harness.model.deletionCheck == nil && harness.account.checkCount == 1)
        #expect(harness.model.accountAlert == nil)
    }

    /// Even if the check has just found out, and the person has signed in
    /// again since.
    @Test(arguments: [AccountDeletion.deleted, .stillThere, .unconfirmed, .sessionExpired, nil])
    func aCheckThatEndsAfterSigningOutChangesNothing(_ found: AccountDeletion?) async {
        let harness = unconfirmed(checkFinds: found, checkWaits: true)
        harness.model.becameActive()
        await harness.account.checkAnswer.untilSomeoneWaits()
        let check = harness.model.deletionCheck
        await harness.model.signOut()
        await harness.model.signIn()
        let macs = harness.model.macs

        harness.account.checkAnswer.letGo()
        await check?.value
        #expect(harness.model.account == .signedIn && harness.model.deletionStage == .idle)
        #expect(harness.model.accountNotice == nil)
        #expect(harness.model.macs == macs && harness.account.isWatching)
        #expect(harness.model.deletionCheck == nil)
    }

    // MARK: Delete Account… again

    @Test func deletingAgainChecksBeforeAppleSheetOpens() async {
        let harness = unconfirmed()
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        harness.account.checkResult = .stillThere
        harness.account.checkAnswer.holds = true
        harness.account.appleSheet.holds = true

        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.checkAnswer.untilSomeoneWaits()
        #expect(harness.model.deletionStage == .deleting && harness.model.isDeletingAccount)
        #expect(harness.account.deleteCount == 0)
        await harness.model.signOut()
        #expect(harness.model.account == .signedIn && harness.account.signOutCount == 0)

        // The account is there, so Apple's sheet opens, with no alert.
        harness.account.checkAnswer.letGo()
        await harness.account.appleSheet.untilSomeoneWaits()
        #expect(harness.model.deletionStage == .confirming && harness.account.deleteCount == 1)
        #expect(harness.model.accountNotice == nil)

        harness.account.appleSheet.letGo()
        await deleting.value
        #expect(harness.model.account == .signedOut && harness.model.accountNotice == nil)
    }

    @Test(arguments: [
        (AccountDeletion.deleted, AccountStatus.signedOut, AccountNotice?.some(.accountDeleted), DeletionStage.idle),
        (.unconfirmed, .signedIn, .deleteUnconfirmed, .unconfirmed),
        (.sessionExpired, .expired, nil, .idle),
    ])
    func deletingAgainDoesNotOpenAppleSheet(_ found: AccountDeletion, _ account: AccountStatus,
                                            _ notice: AccountNotice?, _ stage: DeletionStage) async {
        let harness = unconfirmed()
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        harness.account.checkResult = found
        await harness.model.deleteAccount()
        #expect(harness.account.deleteCount == 0 && harness.account.checkCount == 2)
        #expect(harness.model.account == account)
        #expect(harness.model.accountNotice == notice)
        #expect(harness.model.deletionStage == stage)
    }

    /// Delete was tapped while a check was running. Its answer serves both,
    /// so the account being there isn't news.
    @Test func deletingAgainWaitsForTheCheckThatIsRunning() async {
        let harness = unconfirmed(checkFinds: .stillThere, checkWaits: true)
        harness.model.becameActive()
        await harness.account.checkAnswer.untilSomeoneWaits()
        let deleting = Task { await harness.model.deleteAccount() }
        while harness.model.deletionStage != .deleting { await Task.yield() }

        harness.account.checkAnswer.letGo()
        await deleting.value
        #expect(harness.account.checkCount == 1 && harness.account.deleteCount == 1)
        #expect(harness.model.account == .signedOut && harness.model.accountNotice == nil)
    }

    // MARK: The Macs list says the session has ended

    @Test func theMacsListAloneNeverSaysTheSessionHasExpired() async {
        let harness = unconfirmed()
        harness.model.becameActive()
        await harness.model.deletionCheck?.value
        harness.account.checkAnswer.holds = true
        harness.account.report(.expired)
        await harness.account.checkAnswer.untilSomeoneWaits()
        #expect(harness.account.checkCount == 2)
        #expect(harness.model.account == .signedIn)
        #expect(harness.model.macs.account == .macs([.air(.online)], footnote: .overTheInternet))

        // Nobody can tell yet, so the list can't be loaded for now.
        harness.account.checkAnswer.letGo()
        await harness.model.deletionCheck?.value
        #expect(harness.model.account == .signedIn && harness.model.deletionStage == .unconfirmed)
        #expect(harness.model.macs.account == .unavailable(retrying: false))
        #expect(harness.model.accountNotice == nil)

        // Try Again asks for the list, whose answer starts another check.
        harness.account.checkResult = .deleted
        harness.model.retryAccountMacs()
        #expect(harness.model.macs.account == .unavailable(retrying: true))
        await harness.account.checkAnswer.untilSomeoneWaits()
        harness.account.checkAnswer.letGo()
        await harness.model.deletionCheck?.value
        #expect(harness.account.checkCount == 3)
        #expect(harness.model.account == .signedOut && harness.model.accountNotice == .accountDeleted)
    }

    @Test func theListIsAskedForAgainIfTheAccountIsStillThere() async {
        let harness = unconfirmed(checkFinds: .stillThere, checkWaits: true, accountMacs: .expired)
        harness.model.becameActive()
        await harness.account.checkAnswer.untilSomeoneWaits()
        #expect(harness.model.account == .signedIn && !harness.account.isWatching)
        harness.account.report(.macs([SampleMacs.onAccount(air)]))
        harness.account.checkAnswer.letGo()
        await harness.model.deletionCheck?.value
        #expect(harness.model.accountNotice == .accountStillThere)
        #expect(harness.account.isWatching)
        #expect(harness.model.macs.account == .macs([.air(.online)], footnote: .overTheInternet))
    }

    /// The account goes before the answer to its deletion comes, so the list
    /// may be refused first.
    @Test(arguments: [AccountDeletion.deleted, .unconfirmed])
    func theListDoesNotSayTheSessionHasExpiredDuringADeletion(_ found: AccountDeletion) async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteResult = .success(found)
        harness.account.deleteAnswer.holds = true
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.deleteAnswer.untilSomeoneWaits()
        harness.account.report(.expired)
        #expect(harness.model.account == .signedIn && harness.model.deletionStage == .deleting)
        #expect(harness.account.checkCount == 0)

        harness.account.deleteAnswer.letGo()
        await deleting.value
        #expect(harness.model.account == (found == .deleted ? .signedOut : .signedIn))
        #expect(harness.model.macs.account == (found == .deleted ? .hidden : .unavailable(retrying: false)))
    }

    /// Nothing was deleted, so the list says again why it can't be loaded.
    @Test(arguments: [AccountError.cancelled, .differentAppleAccount, .failed])
    func aSessionThatExpiredUnderAppleSheetShowsAfterIt(_ error: AccountError) async {
        let harness = Harness(signedIn: true, accountMacs: .macs([]))
        harness.account.deleteResult = .failure(error)
        harness.account.appleSheet.holds = true
        harness.model.becameActive()
        let deleting = Task { await harness.model.deleteAccount() }
        await harness.account.appleSheet.untilSomeoneWaits()
        harness.account.report(.expired)
        #expect(harness.model.account == .signedIn && harness.model.deletionStage == .confirming)
        harness.account.appleSheet.letGo()
        await deleting.value
        #expect(harness.model.account == .expired && harness.model.macs.account == .expired)
    }
}
