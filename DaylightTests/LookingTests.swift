import Testing
@testable import Daylight

/// Looking for Macs on this network (sections 4.1 and 4.6).
@MainActor
struct LookingTests {
    @Test func looksOnceActiveAndSaysNoneFoundAfterTheSearchTime() async {
        let harness = Harness(waits: [.search])
        #expect(!harness.discovery.isLooking)
        harness.model.becameActive()
        #expect(harness.discovery.isLooking)
        #expect(harness.model.macs.isLookingOnly)
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.isEmpty)
    }

    @Test func showsMacsAsTheyAreFound() {
        let harness = Harness()
        harness.model.becameActive()
        harness.discovery.report(.found([SampleMacs.studio]))
        #expect(harness.model.macs.network == .macs([.studio(.notPaired(hostName: "studio.local"))]))
        harness.discovery.report(.found([]))
        #expect(harness.model.macs.network == .looking)
    }

    @Test func tryAgainLooksForTheWholeSearchTimeAgain() async {
        let harness = Harness(waits: [.search])
        harness.model.becameActive()
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.isEmpty)

        harness.model.lookAgain()
        #expect(harness.discovery.startCount == 2)
        #expect(harness.model.macs.isLookingOnly)
        await harness.model.searchTimer?.value
        #expect(harness.model.macs.isEmpty)
    }

    @Test func explainsLocalNetworkOffAndRecoversWhenItIsTurnedOn() {
        let harness = Harness(nearby: .localNetworkDenied)
        harness.model.becameActive()
        #expect(harness.model.macs.network == .localNetworkOff)
        harness.discovery.report(.found([SampleMacs.studio]))
        #expect(harness.model.macs.network == .macs([.studio(.notPaired(hostName: "studio.local"))]))
    }

    @Test func stopsLookingInTheBackgroundAndKeepsWhatItFound() {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.movedToBackground()
        #expect(!harness.discovery.isLooking)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
        harness.model.becameActive()
        #expect(harness.discovery.isLooking)
        #expect(harness.discovery.startCount == 2)
    }

    @Test func looksOnlyWhileMacsIsOnScreen() async {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: SampleMacs.studioID)
        // Connecting, then the desktop, cover Macs.
        #expect(!harness.discovery.isLooking)
        await harness.model.connectTask?.value
        #expect(!harness.discovery.isLooking)
        harness.model.lookAgain()
        #expect(harness.discovery.startCount == 1)

        harness.model.disconnect()
        #expect(harness.discovery.isLooking)
        #expect(harness.discovery.startCount == 2)
    }

    /// Pair's first step says what was found on this network, and Enter
    /// Address lists the Mac it finds, so looking carries on while Pair
    /// is open over Macs, as it does under Settings.
    @Test func keepsLookingWhilePairIsOpenOverMacs() {
        let harness = Harness(nearby: .found([SampleMacs.studio]))
        harness.model.becameActive()
        harness.model.startPairing(SampleMacs.studioID)
        #expect(harness.model.pairingStep != nil)
        #expect(harness.discovery.isLooking)

        harness.model.closePairing()
        harness.model.enterAddress()
        #expect(harness.model.pairingStep == .address(.editing))
        #expect(harness.discovery.isLooking)
        #expect(harness.discovery.startCount == 1)
    }

    @Test func looksAgainOnceASessionsEndIsAnswered() async {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: SampleMacs.studioID)
        await harness.model.connectTask?.value
        harness.connections.session?.end(.endedByHost)
        // The alert shows over the desktop's last picture.
        #expect(!harness.discovery.isLooking)
        harness.model.dismissAlert()
        #expect(harness.discovery.isLooking)
    }

    @Test func looksAgainWhenConnectingFailsOverMacs() async {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio],
                              connectionOutcome: .fail(.noPath))
        harness.model.becameActive()
        harness.model.connect(to: SampleMacs.studioID)
        await harness.model.connectTask?.value
        #expect(harness.model.alert != nil)
        #expect(harness.discovery.isLooking)
        #expect(harness.discovery.startCount == 2)
    }

    @Test func waitsAsLongAsTheDesignSays() {
        let timing = Timing()
        #expect(timing.search == .seconds(10))
        // The pairing service says when a PIN expires, 90 seconds on.
        #expect(timing.pinBackstop == .seconds(10))
    }
}
