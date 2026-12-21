import Testing
@testable import Daylight

/// A Mac on this network counts as paired only once it proves it, over a
/// connection pinned to the certificate this device paired with. A host
/// that claims a paired Mac's ID without proving it isn't listed, until
/// this device forgets the Mac.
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
        // What answers isn't listed, and Studio Mac stays not found.
        #expect(harness.model.macs.network == .noneFound)
        #expect(harness.model.macs.otherPaired == [.studio(.notOnThisNetwork)])

        harness.model.connect(to: studio.id)
        #expect(harness.connections.routes.isEmpty)
        #expect(harness.model.alert?.reason == .failed(.notFound))
    }

    @Test func forgettingTheMacThenPairingAgainProvesIt() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], waits: [.search])
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.network == .noneFound)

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
