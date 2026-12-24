import Testing
@testable import Daylight

/// The rules for what Macs shows, from the boards and sections 4.1–4.6.
struct MacsListTests {
    // As discovery reports them once they prove they're paired. They count
    // as paired only while this device keeps the pairing.
    private let studio = SampleMacs.studio.proved
    private let air = SampleMacs.air.proved
    private let pairedStudio = SampleMacs.pairedStudio
    private let pairedAir = SampleMacs.pairedAir
    /// Looked for the whole search time.
    private let searched = Nearby(searchedLongEnough: true)

    private func list(nearby: Nearby = Nearby(), pairs: [PairedMac] = [], account: AccountStatus = .signedOut,
                      accountMacs: AccountMacs = .loading) -> MacsList {
        MacsList(nearby: nearby, pairs: pairs, account: account, accountMacs: accountMacs)
    }

    @Test func looksFullScreenUntilItFindsAMacOrTheSearchTimeEnds() {
        let looking = list()
        #expect(looking.network == .looking)
        #expect(looking.isLookingOnly)
        #expect(!looking.isEmpty)

        let none = list(nearby: searched)
        #expect(none.network == .noneFound)
        #expect(none.isEmpty)
        #expect(!none.isLookingOnly)
    }

    @Test func offersConnectForAPairedMacOnThisNetworkAndPairForAnother() {
        let macs = list(nearby: Nearby(macs: [studio, air]), pairs: [pairedStudio])
        #expect(macs.network == .macs([.air(.notPaired(hostName: "macbook-air.local")), .studio(.online)]))
        #expect(!macs.isLookingOnly)
        #expect(!macs.isEmpty)
    }

    @Test func listsAMacReportedWithoutItsPairingAsOneToPairWith() {
        // Discovery reports a computer that claims Studio Mac's ID without
        // proving it apart from the Macs. If it's among them anyway, it's
        // one to pair with, and the pairing is listed apart.
        let claimant = SampleMacs.studio
        let macs = list(nearby: Nearby(macs: [claimant], searchedLongEnough: true), pairs: [pairedStudio])
        #expect(macs.network == .macs([.studio(.notPaired(hostName: "studio.local"))]))
        #expect(macs.otherPaired == [.studio(.notOnThisNetwork)])
        #expect(macs.isLarge(.studio(.notPaired(hostName: "studio.local"))))
        #expect(!macs.isLarge(.studio(.notOnThisNetwork)))

        let signedIn = list(nearby: Nearby(macs: [claimant], searchedLongEnough: true), pairs: [pairedStudio],
                            account: .signedIn, accountMacs: .loaded([SampleMacs.onAccount(claimant)]))
        #expect(signedIn.account == .macs([.studio(.online)], footnote: .overTheInternet))
    }

    @Test func listsAMacOnBothListsOnceUnderOnThisNetwork() {
        // Matched by pairing identity, not by name (A15).
        let renamed = AccountMac(id: SampleMacs.studioID, name: "Studio", isOnline: true)
        let macs = list(nearby: Nearby(macs: [studio], searchedLongEnough: true), pairs: [pairedStudio, pairedAir],
                        account: .signedIn, accountMacs: .loaded([renamed, SampleMacs.onAccount(air)]))
        #expect(macs.network == .macs([.studio(.online)]))
        #expect(macs.account == .macs([.air(.online)], footnote: .overTheInternet))
        #expect(macs.otherPaired.isEmpty)
    }

    @Test func listsTheAccountsOtherMacsAndWhetherTheyAreOnline() {
        // Away from home: nothing here, Studio Mac hosting, MacBook Air not.
        let macs = list(nearby: searched, pairs: [pairedStudio, pairedAir], account: .signedIn,
                        accountMacs: .loaded([SampleMacs.onAccount(studio), SampleMacs.onAccount(air, online: false)]))
        #expect(macs.network == .noneFound)
        #expect(!macs.isEmpty)
        #expect(macs.account == .macs([.studio(.online), .air(.notOnline)], footnote: .whileHosting))
        #expect(macs.otherPaired.isEmpty)
    }

    @Test func listsOnlyPairedMacsOnTheAccount() {
        // Pairing happens on the same network (A4), so a Mac on the account
        // that this device isn't paired with can't connect from here.
        let macs = list(nearby: searched, pairs: [pairedAir], account: .signedIn,
                        accountMacs: .loaded([SampleMacs.onAccount(studio), SampleMacs.onAccount(air)]))
        #expect(macs.account == .macs([.air(.online)], footnote: .overTheInternet))

        let unpaired = list(nearby: searched, account: .signedIn, accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(unpaired.account == .hidden)
        #expect(unpaired.isEmpty)
    }

    @Test func hidesOnYourAccountWhenItsMacsAreAllOnThisNetwork() {
        let macs = list(nearby: Nearby(macs: [studio], searchedLongEnough: true), pairs: [pairedStudio],
                        account: .signedIn, accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(macs.account == .hidden)
    }

    @Test func callsAPairedMacNotOnThisNetworkOnlyOnceTheSearchTimeEnds() {
        let looking = list(nearby: Nearby(macs: [studio]), pairs: [pairedStudio, pairedAir])
        #expect(looking.otherPaired.isEmpty)

        let searchedHere = list(nearby: Nearby(macs: [studio], searchedLongEnough: true), pairs: [pairedStudio, pairedAir])
        #expect(searchedHere.otherPaired == [.air(.notOnThisNetwork)])
        #expect(searchedHere.suggestsSignIn)
    }

    @Test func listsPairedMacsThatAreNotOnTheAccountWhenSignedIn() {
        let macs = list(nearby: Nearby(macs: [studio], searchedLongEnough: true), pairs: [pairedStudio, pairedAir],
                        account: .signedIn, accountMacs: .loaded([]))
        #expect(macs.account == .hidden)
        #expect(macs.otherPaired == [.air(.notOnThisNetwork)])
        #expect(!macs.suggestsSignIn)
    }

    @Test(arguments: [
        (AccountStatus.expired, AccountMacs.loading, MacsList.Account.expired),
        (.signedIn, .unavailable(retrying: false), .unavailable(retrying: false)),
        (.signedIn, .unavailable(retrying: true), .unavailable(retrying: true)),
        (.signedIn, .loading, .loading),
    ])
    func accountProblemsNeverHideMacsOnThisNetwork(_ status: AccountStatus, _ accountMacs: AccountMacs,
                                                   _ section: MacsList.Account) {
        let macs = list(nearby: Nearby(macs: [studio], searchedLongEnough: true), pairs: [pairedStudio, pairedAir],
                        account: status, accountMacs: accountMacs)
        #expect(macs.network == .macs([.studio(.online)]))
        #expect(macs.account == section)
        // Until the account's list arrives, a paired Mac may still be on it,
        // so it isn't called "Not on this network".
        #expect(macs.otherPaired.isEmpty)
    }

    @Test func showsTheFullNoMacsFoundCardOnlyWhenNothingElseIsOnScreen() {
        let signedOut = list(nearby: searched)
        #expect(signedOut.isEmpty)
        // "Away from home? Sign in with Apple in Daylight Settings…"
        #expect(signedOut.suggestsSignIn)

        let signedIn = list(nearby: searched, account: .signedIn, accountMacs: .loaded([]))
        #expect(signedIn.isEmpty)
        #expect(!signedIn.suggestsSignIn)

        // Otherwise one line: "No Macs found on this network."
        #expect(!list(nearby: searched, account: .expired).isEmpty)
        #expect(!list(nearby: searched, account: .signedIn, accountMacs: .unavailable(retrying: false)).isEmpty)
        #expect(!list(nearby: searched, pairs: [pairedAir]).isEmpty)
    }

    @Test func localNetworkOffReplacesOnThisNetworkAndKeepsTheAccount() {
        let denied = Nearby(macs: [studio], localNetworkDenied: true, searchedLongEnough: true)
        let signedOut = list(nearby: denied, pairs: [pairedStudio, pairedAir])
        #expect(signedOut.network == .localNetworkOff)
        // The app can't tell whether a paired Mac is on this network.
        #expect(signedOut.otherPaired.isEmpty)
        #expect(!signedOut.isLookingOnly)
        #expect(!signedOut.isEmpty)

        let signedIn = list(nearby: denied, pairs: [pairedStudio], account: .signedIn,
                            accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(signedIn.network == .localNetworkOff)
        #expect(signedIn.account == .macs([.studio(.online)], footnote: .overTheInternet))
    }

    @Test func showsMacsOnThisNetworkLargeAndOthersInRows() {
        // At home: the account's other Mac is a row (MacsSignedIn).
        let atHome = list(nearby: Nearby(macs: [studio], searchedLongEnough: true), pairs: [pairedStudio, pairedAir],
                          account: .signedIn, accountMacs: .loaded([SampleMacs.onAccount(air)]))
        #expect(atHome.isLarge(.studio(.online)))
        #expect(!atHome.isLarge(.air(.online)))

        // Away: online Macs on the account are large, others rows (MacsAway).
        let away = list(nearby: searched, pairs: [pairedStudio, pairedAir], account: .signedIn,
                        accountMacs: .loaded([SampleMacs.onAccount(studio), SampleMacs.onAccount(air, online: false)]))
        #expect(away.isLarge(.studio(.online)))
        #expect(!away.isLarge(.air(.notOnline)))

        // Other paired Macs are rows (MacsReady).
        let ready = list(nearby: Nearby(macs: [studio], searchedLongEnough: true), pairs: [pairedStudio, pairedAir])
        #expect(ready.isLarge(.studio(.online)))
        #expect(!ready.isLarge(.air(.notOnThisNetwork)))
    }

    // MARK: Computers that couldn't be verified

    /// A computer that says it's `mac` but couldn't prove it, under a name
    /// of its own.
    private func claim(_ mac: NearbyMac) -> UnverifiedMac {
        UnverifiedMac(id: mac.id, name: "Another Name", hostName: "another.local")
    }

    @Test func listsAComputerThatCouldNotBeVerifiedInPlaceOfItsPairedMac() {
        // Signed out (4c-1): one row, by the name this device knows, and no
        // second row under Other Paired Macs.
        let macs = list(nearby: Nearby(unverified: [claim(studio)], searchedLongEnough: true),
                        pairs: [pairedStudio, pairedAir])
        #expect(macs.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))
        #expect(macs.otherPaired == [.air(.notOnThisNetwork)])
        #expect(macs.unverifiedNote == nil)
        #expect(!macs.isLarge(.studio(.notVerified(isOnlineOnAccount: false))))
        #expect(!macs.suggestsEnterAddress && !macs.isEmpty && !macs.isLookingOnly)
        // It needn't wait for the search to end.
        #expect(list(nearby: Nearby(unverified: [claim(studio)]), pairs: [pairedStudio]).network == macs.network)

        // The same when Studio Mac isn't on the account.
        let notThere = list(nearby: Nearby(unverified: [claim(studio)], searchedLongEnough: true),
                            pairs: [pairedStudio, pairedAir], account: .signedIn,
                            accountMacs: .loaded([SampleMacs.onAccount(air)]))
        #expect(notThere.network == macs.network && notThere.unverifiedNote == nil)
    }

    /// Anyone can claim a Mac's ID, so it changes nothing on the account
    /// (4c-3 to 4c-5).
    @Test(arguments: [
        (AccountStatus.signedIn, AccountMacs.loaded([SampleMacs.onAccount(SampleMacs.studio)])),
        (.signedIn, .loaded([SampleMacs.onAccount(SampleMacs.studio, online: false)])),
        (.signedIn, .loaded([SampleMacs.onAccount(SampleMacs.studio), SampleMacs.onAccount(SampleMacs.air, online: false)])),
        (.signedIn, .loading), (.signedIn, .unavailable(retrying: false)), (.expired, .loading), (.signedOut, .loading),
    ])
    func aComputerThatCouldNotBeVerifiedNeverChangesTheAccount(_ status: AccountStatus, _ accountMacs: AccountMacs) {
        let without = list(nearby: searched, pairs: [pairedStudio, pairedAir], account: status, accountMacs: accountMacs)
        let with = list(nearby: Nearby(unverified: [claim(studio)], searchedLongEnough: true),
                        pairs: [pairedStudio, pairedAir], account: status, accountMacs: accountMacs)
        #expect(with.account == without.account)
        if case .macs(let cards, _) = with.account {
            #expect(cards.map(with.isLarge) == cards.map(without.isLarge))
            #expect(cards.map(with.isLarge) == cards.map { $0.status == .online })
        }
    }

    @Test func pairAgainStandsBackOnlyWhileTheMacIsOnlineOnTheAccount() {
        let nearby = Nearby(unverified: [claim(studio)], searchedLongEnough: true)
        let online = list(nearby: nearby, pairs: [pairedStudio], account: .signedIn,
                          accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(online.network == .macs([.studio(.notVerified(isOnlineOnAccount: true))]))
        #expect(online.unverifiedNote == .one(name: "Studio Mac"))

        let notOnline = list(nearby: nearby, pairs: [pairedStudio], account: .signedIn,
                             accountMacs: .loaded([SampleMacs.onAccount(studio, online: false)]))
        #expect(notOnline.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))
        #expect(notOnline.unverifiedNote == .one(name: "Studio Mac"))

        // The list isn't known, so nothing says Studio Mac is on it.
        for (status, accountMacs) in [(AccountStatus.signedIn, AccountMacs.unavailable(retrying: false)),
                                      (.signedIn, .loading), (.expired, .loading)] {
            let unknown = list(nearby: nearby, pairs: [pairedStudio], account: status, accountMacs: accountMacs)
            #expect(unknown.network == notOnline.network && unknown.unverifiedNote == nil)
        }
    }

    @Test func saysOnceThatSeveralComputersCouldNotBeVerified() {
        let nearby = Nearby(unverified: [claim(studio), claim(air)], searchedLongEnough: true)
        let macs = list(nearby: nearby, pairs: [pairedStudio, pairedAir], account: .signedIn,
                        accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(macs.network == .macs([.air(.notVerified(isOnlineOnAccount: false)),
                                       .studio(.notVerified(isOnlineOnAccount: true))]))
        #expect(macs.unverifiedNote == .several)
        #expect(list(nearby: nearby, pairs: [pairedStudio, pairedAir]).unverifiedNote == nil)
    }

    /// The row, its line and the account's row all name the same Mac.
    @Test func namesAComputerThatCouldNotBeVerifiedAsTheAccountDoes() {
        let renamed = AccountMac(id: studio.id, name: "Studio", isOnline: false)
        let macs = list(nearby: Nearby(unverified: [claim(studio)]), pairs: [pairedStudio], account: .signedIn,
                        accountMacs: .loaded([renamed]))
        #expect(macs.network == .macs([MacCard(id: studio.id, name: "Studio",
                                               status: .notVerified(isOnlineOnAccount: false))]))
        #expect(macs.unverifiedNote == .one(name: "Studio"))
    }

    @Test func listsComputersThatCouldNotBeVerifiedAfterTheMacs() {
        // MacBook Air is verified here, so it's large, and the account's
        // Studio Mac is a row, as it is with nothing else on this network.
        let home = list(nearby: Nearby(macs: [air], unverified: [claim(studio)]), pairs: [pairedStudio, pairedAir],
                        account: .signedIn, accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(home.network == .macs([.air(.online), .studio(.notVerified(isOnlineOnAccount: true))]))
        #expect(home.isLarge(.air(.online)) && !home.isLarge(.studio(.online)))
        #expect(!home.isLarge(.studio(.notVerified(isOnlineOnAccount: true))))

        // A Mac to pair with still suggests Enter Address, as it would alone.
        let mini = NearbyMac(id: MacID("sample-mac-mini"), name: "Zed", hostName: "zed.local")
        let toPair = list(nearby: Nearby(macs: [mini], unverified: [claim(studio)]), pairs: [pairedStudio])
        #expect(toPair.network == .macs([MacCard(id: mini.id, name: "Zed", status: .notPaired(hostName: "zed.local")),
                                         .studio(.notVerified(isOnlineOnAccount: false))]))
        #expect(toPair.suggestsEnterAddress)
    }

    @Test func leavesOutAClaimToAMacThatIsListedOrNotPaired() {
        let verified = list(nearby: Nearby(macs: [studio], unverified: [claim(studio)]), pairs: [pairedStudio])
        #expect(verified.network == .macs([.studio(.online)]))
        let forgotten = list(nearby: Nearby(unverified: [claim(studio)], searchedLongEnough: true))
        #expect(forgotten.network == .noneFound)
        let denied = list(nearby: Nearby(unverified: [claim(studio)], localNetworkDenied: true), pairs: [pairedStudio],
                          account: .signedIn, accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(denied.network == .localNetworkOff && denied.unverifiedNote == nil)
    }

    // MARK: Suggestions

    @Test func suggestsEnterAddressUntilAMacOnThisNetworkIsPaired() {
        #expect(list(nearby: Nearby(macs: [studio, air])).suggestsEnterAddress)
        #expect(!list(nearby: Nearby(macs: [studio, air]), pairs: [pairedStudio]).suggestsEnterAddress)
        // Nothing Found has its own Enter Address.
        #expect(!list(nearby: searched).suggestsEnterAddress)
        #expect(!list().suggestsEnterAddress)
    }

    @Test func showsTheFullLocalNetworkCardOnlyWhenNothingElseIsOnScreen() {
        let denied = Nearby(localNetworkDenied: true, searchedLongEnough: true)
        #expect(list(nearby: denied, pairs: [pairedStudio]).isLocalNetworkOffOnly)
        #expect(list(nearby: denied, pairs: [pairedStudio], account: .signedIn).isLocalNetworkOffOnly)

        // Signed in with Macs on the account, it is one line (MacsLocalOff).
        let signedIn = list(nearby: denied, pairs: [pairedStudio], account: .signedIn,
                            accountMacs: .loaded([SampleMacs.onAccount(studio)]))
        #expect(!signedIn.isLocalNetworkOffOnly)
        #expect(!list(nearby: denied, account: .expired).isLocalNetworkOffOnly)
    }

    @Test func listsHostingMacsFirstOnTheAccountThenByName() {
        let mini = AccountMac(id: MacID("mini"), name: "Mac mini", isOnline: true)
        let pairs = [pairedStudio, pairedAir, PairedMac(id: mini.id, name: mini.name)]
        let macs = list(nearby: searched, pairs: pairs, account: .signedIn,
                        accountMacs: .loaded([SampleMacs.onAccount(air, online: false), SampleMacs.onAccount(studio), mini]))
        guard case .macs(let cards, _) = macs.account else {
            Issue.record("Expected cards")
            return
        }
        #expect(cards.map(\.id) == [mini.id, SampleMacs.studioID, SampleMacs.airID])
    }

    @Test func sortsMacsByNameAsFinderDoes() {
        let ten = NearbyMac(id: MacID("ten"), name: "Mac 10", hostName: "mac-10.local")
        let nine = NearbyMac(id: MacID("nine"), name: "Mac 9", hostName: "mac-9.local")
        let twin = NearbyMac(id: MacID("a-twin"), name: "Mac 9", hostName: "mac-9-2.local")
        guard case .macs(let cards) = list(nearby: Nearby(macs: [ten, nine, twin])).network else {
            Issue.record("Expected cards")
            return
        }
        #expect(cards.map(\.id) == [twin.id, nine.id, ten.id])
    }

    /// A pairing with Sunshine is for this network alone, whatever the
    /// account lists with its ID.
    @Test func neverListsASunshineComputerFromTheAccount() {
        let linux = AccountMac(id: SampleMacs.linuxID, name: "Not Linux", isOnline: true)
        let macs = list(nearby: searched, pairs: [SampleMacs.pairedLinux], account: .signedIn,
                        accountMacs: .loaded([linux]))
        #expect(macs.account == .hidden)
        #expect(macs.otherPaired == [MacCard(id: SampleMacs.linuxID, name: "Linux PC", status: .notOnThisNetwork,
                                             kind: .sunshine)])
    }
}
