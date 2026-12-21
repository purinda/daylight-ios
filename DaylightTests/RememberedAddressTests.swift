import Testing
@testable import Daylight

/// Paired Macs found at the address each was last found at, as well as
/// with Bonjour, while Macs is on screen.
@MainActor
struct RememberedAddressTests {
    /// Studio Mac at the address it was last found at, with Show on Local
    /// Network off, so Bonjour doesn't find it.
    private let studio = SampleMacs.studioAtAddress

    @Test func listsAPairedMacAtItsLastAddressOnceItsCheckReturns() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.becameActive()
        #expect(harness.model.macs.network == .looking)
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    @Test func doesNotListAMacThatDoesNotProveItAtItsLastAddress() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio], waits: [.search])
        harness.pairing.removedThisDevice = [studio.id]
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.becameActive()
        await harness.discovery.checks?.value
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.network == .noneFound)
        #expect(harness.model.macs.otherPaired == [.studio(.notOnThisNetwork)])
    }

    @Test func checksAgainOnTryAgain() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio], waits: [.search])
        harness.model.becameActive()
        await harness.discovery.checks?.value
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.network == .noneFound)

        // Studio Mac starts hosting at the address it was last found at.
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.lookAgain()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    @Test func stopsCheckingWhenMacsGoesAwayAndChecksAgainWhenItIsBack() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.discovery.checksWait = true
        harness.model.becameActive()
        let checks = harness.discovery.checks
        harness.model.movedToBackground()
        #expect(checks?.isCancelled == true)
        await checks?.value
        #expect(harness.model.macs.network == .looking)

        harness.discovery.checksWait = false
        harness.model.becameActive()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    @Test func listsAMacFoundBothWaysOnce() async {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.becameActive()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }
}
