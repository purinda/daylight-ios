import Testing
@testable import Daylight

/// A Mac on this network counts as paired only once it proves it, over a
/// connection pinned to the certificate this device paired with. A host
/// that claims a paired Mac's ID without proving it is "Not verified", and
/// can only be paired with again.
@MainActor
struct ProvedPairingTests {
    private let studio = SampleMacs.studio

    @Test func connectsOnlyToAMacThatProvedItIsPaired() async {
        let harness = Harness(pairs: [SampleMacs.pairedStudio], waits: [.search])
        // Studio Mac removed this device, so it can't prove the pairing.
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        harness.discovery.report(.found([studio]))
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))
        #expect(harness.model.macs.otherPaired.isEmpty)

        harness.model.connect(to: studio.id)
        #expect(harness.connections.routes.isEmpty)
        #expect(harness.model.alert?.reason == .failed(.notFound))
    }

    /// Connect under On Your Account goes over the internet to the Mac
    /// itself, never to the computer on this network that claims to be it.
    @Test func connectsOverTheInternetWhileAComputerHereClaimsToBeTheMac() async {
        let onAccount = SampleMacs.onAccount(studio)
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], signedIn: true,
                              accountMacs: .macs([onAccount]))
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        #expect(harness.model.macs.account == .macs([.studio(.online)], footnote: .overTheInternet))
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(harness.connections.routes == [.internet(onAccount)])
    }

    /// Discovery reports a change in what can't be verified even when the
    /// Macs are the same.
    @Test func showsAComputerThatCouldNotBeVerifiedOnlyWhileItAnswers() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio], waits: [.search])
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.network == .noneFound)
        harness.discovery.report(.found([studio]))
        #expect(harness.model.macs.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))
        harness.discovery.report(.found([]))
        #expect(harness.model.macs.network == .noneFound)
        #expect(harness.model.macs.otherPaired == [.studio(.notOnThisNetwork)])
    }

    @Test func forgettingTheMacThenPairingAgainProvesIt() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], waits: [.search])
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))

        // Settings › Studio Mac › Forget: what answers is one to pair with.
        harness.model.forget(studio.id)
        #expect(harness.model.macs.network == .macs([.studio(.notPaired(hostName: "studio.local"))]))
        #expect(harness.model.macs.otherPaired.isEmpty)

        harness.model.startPairing(studio.id)
        harness.model.continuePairing()
        await harness.model.pairingTask?.value
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
        #expect(harness.model.macs.otherPaired.isEmpty)
        // Discovery agrees from then on.
        harness.discovery.report(.found([studio]))
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    // MARK: Pairing again

    /// Pair Again goes to the computer that was found, says the name this
    /// device knows, and keeps the pairing until the new one is made.
    @Test func pairsAgainWithAComputerThatCouldNotBeVerified() async {
        let harness = Harness(nearby: .found([NearbyMac(id: studio.id, name: "Another Name", hostName: "studio-2.local")]),
                              pairs: [SampleMacs.pairedStudio])
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        harness.model.pairAgain(studio.id)
        let mac = NearbyMac(id: studio.id, name: "Studio Mac", hostName: "studio-2.local")
        #expect(harness.model.pairingStep == .start(mac))
        #expect(harness.model.isPairingAgain(with: mac))
        #expect(!harness.model.isOnAccount(studio.id))

        harness.model.continuePairing()
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
        await harness.model.pairingTask?.value
        #expect(harness.pairing.requests.map(\.mac) == [mac])
        #expect(harness.model.pairingStep == .paired(mac))
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
        #expect(harness.model.nearby.unverified.isEmpty)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        // It's the paired Mac from now on, so Connect Now opens it.
        harness.model.connectAfterPairing()
        await harness.model.connectTask?.value
        #expect(harness.connections.routes == [.local(mac.proved)])
    }

    @Test(arguments: [PairingFailure.declined, .expired, .wrongPIN])
    func keepsThePairingWhenPairingAgainFails(_ failure: PairingFailure) async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], pairingOutcome: .fail(failure))
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        harness.model.pairAgain(studio.id)
        harness.model.continuePairing()
        await harness.model.pairingTask?.value
        #expect(harness.model.pairingAlert?.failure == failure)

        harness.model.closePairing()
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
        #expect(harness.model.nearby.unverified.map(\.id) == [studio.id])
        #expect(harness.model.nearby.macs.isEmpty)
    }

    /// The name on the account's row is the one Pair Again says, so both
    /// name the same Mac.
    @Test func pairsAgainUnderTheAccountsNameForTheMac() {
        let renamed = AccountMac(id: studio.id, name: "Studio", isOnline: false)
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], signedIn: true,
                              accountMacs: .macs([renamed]))
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        harness.model.pairAgain(studio.id)
        #expect(harness.model.pairingStep?.mac?.name == "Studio")
        #expect(harness.model.isOnAccount(studio.id))
    }

    @Test func pairsAgainOnlyWithAComputerThatCouldNotBeVerified() {
        let harness = Harness(nearby: .found([studio, SampleMacs.air]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        // Studio Mac proved itself, and MacBook Air isn't paired.
        harness.model.pairAgain(studio.id)
        harness.model.pairAgain(SampleMacs.airID)
        #expect(harness.model.pairingStep == nil)
        #expect(!harness.model.isPairingAgain(with: SampleMacs.air))

        // Nothing is left to pair again with once Local Network is off.
        harness.pairing.removedThisDevice = [studio.id]
        harness.discovery.report(.found([studio]))
        #expect(harness.model.nearby.unverified.map(\.id) == [studio.id])
        harness.discovery.report(.localNetworkDenied)
        #expect(harness.model.nearby.unverified.isEmpty)
    }

    @Test func aPairedMacsNameFollowsTheMac() {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        // A check found Studio Mac with a new name, and saved it.
        let renamed = PairedMac(id: studio.id, name: "Studio")
        harness.pairing.save(renamed)
        harness.discovery.report(.found([NearbyMac(id: studio.id, name: "Studio", hostName: "studio.local")]))
        #expect(harness.model.pairs == [renamed])
        #expect(harness.model.macs.network == .macs([MacCard(id: studio.id, name: "Studio", status: .online)]))
    }
}
