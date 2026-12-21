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

    @Test func waitsAsLongAsTheDesignSays() {
        let timing = Timing()
        #expect(timing.search == .seconds(10))
        #expect(timing.pairingSearch == .seconds(10))
        // "Expires in 1:30"
        #expect(timing.pin == .seconds(90))
    }
}
