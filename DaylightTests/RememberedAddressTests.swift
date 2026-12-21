import Testing
@testable import Daylight

/// Paired Macs found at the address each was last found at, as well as
/// with Bonjour, while Macs is on screen.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RememberedAddressTests {
    /// Studio Mac at the address it was last found at, with Show on Local
    /// Network off, so Bonjour doesn't find it.
    private let studio = SampleMacs.studioAtAddress
    /// MacBook Air at the address it was last found at, which Bonjour
    /// doesn't find either.
    private let air = NearbyMac(id: SampleMacs.airID, name: "MacBook Air", hostName: "192.168.1.21")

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
        harness.discovery.checksThatWait = [studio.id]
        harness.model.becameActive()
        let checks = harness.discovery.checks
        harness.model.movedToBackground()
        #expect(checks?.isCancelled == true)
        await checks?.value
        #expect(harness.model.macs.network == .looking)

        harness.discovery.checksThatWait = []
        harness.model.becameActive()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    @Test func checksAgainWhenThisIPhoneJoinsTheMacsNetwork() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        // The path looking started on.
        harness.discovery.networkChanged(to: Paths.cellular)
        await harness.discovery.checks?.value
        #expect(harness.discovery.checkRounds == 1)
        #expect(harness.model.macs.network == .looking)

        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.discovery.networkChanged(to: Paths.wiFi)
        await harness.discovery.checks?.value
        #expect(harness.discovery.checkRounds == 2)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    @Test func checksAgainWhenThisIPhoneMovesToAnotherWiFiNetwork() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.discovery.networkChanged(to: Paths.wiFi)
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .looking)

        // The office network, where Studio Mac is, on the same interface.
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.discovery.networkChanged(to: Paths.otherWiFi)
        await harness.discovery.checks?.value
        #expect(harness.discovery.checkRounds == 2)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }

    @Test func stopsListingAMacThatNoLongerAnswersAfterTheNetworkChanges() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.becameActive()
        harness.discovery.networkChanged(to: Paths.wiFiAndVPN)
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        // The VPN that reached Studio Mac disconnects.
        harness.discovery.macsAtRememberedAddresses = []
        harness.discovery.networkChanged(to: Paths.wiFi)
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .looking)
    }

    @Test func listsEachMacAsSoonAsItsCheckReturns() async throws {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        harness.discovery.macsAtRememberedAddresses = [studio, air]
        harness.discovery.checksThatWait = [air.id]
        harness.model.becameActive()
        try await harness.discovery.untilChecksWait()
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        harness.discovery.returnChecksThatWait()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.air(.online), .studio(.online)]))
    }

    @Test func keepsListingAMacUntilTheRoundThatDoesNotFindItEnds() async throws {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.becameActive()
        harness.discovery.networkChanged(to: Paths.wiFi)
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        // On the office network, Studio Mac doesn't answer, and its check
        // takes its time to give up.
        harness.discovery.macsAtRememberedAddresses = []
        harness.discovery.checksThatWait = [studio.id]
        harness.discovery.networkChanged(to: Paths.otherWiFi)
        try await harness.discovery.untilChecksWait()
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        harness.discovery.returnChecksThatWait()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .looking)
    }

    @Test func aRoundCancelledByANewerOneChangesNothing() async throws {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.becameActive()
        harness.discovery.networkChanged(to: Paths.wiFi)
        await harness.discovery.checks?.value

        // On the office network, MacBook Air answers and Studio Mac doesn't,
        // and both checks take their time.
        harness.discovery.macsAtRememberedAddresses = [air]
        harness.discovery.checksThatWait = [studio.id, air.id]
        harness.discovery.networkChanged(to: Paths.otherWiFi)
        try await harness.discovery.untilChecksWait()
        let cancelled = harness.discovery.checks

        // The network changes again before that round ends.
        harness.discovery.networkChanged(to: Paths.wiFiAndVPN)
        #expect(cancelled?.isCancelled == true)
        await cancelled?.value
        try await harness.discovery.untilChecksWait()
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        harness.discovery.returnChecksThatWait()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.air(.online)]))
    }

    @Test func checksAgainOnlyOnChangesThatMayBringAMacWithinReach() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.discovery.networkChanged(to: Paths.wiFi)
        harness.discovery.networkChanged(to: Paths.wiFi)
        harness.discovery.networkChanged(to: Paths.offline)
        #expect(harness.discovery.checkRounds == 1)
        harness.discovery.networkChanged(to: Paths.wiFi)
        #expect(harness.discovery.checkRounds == 2)
        harness.discovery.networkChanged(to: Paths.wiFiAndVPN)
        #expect(harness.discovery.checkRounds == 3)
        await harness.discovery.checks?.value
    }

    @Test func doesNotCheckWhenTheNetworkChangesWhileNotLooking() async {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        await harness.discovery.checks?.value
        harness.model.movedToBackground()
        harness.discovery.networkChanged(to: Paths.wiFi)
        harness.discovery.networkChanged(to: Paths.wiFiAndVPN)
        #expect(harness.discovery.checkRounds == 1)
    }

    /// Which updates of the path call for checking again.
    @Test(arguments: [
        (nil, Paths.wiFi, false),
        (Paths.cellular, Paths.wiFi, true),
        (Paths.wiFi, Paths.wiFiAndVPN, true),
        (Paths.wiFiAndVPN, Paths.wiFi, true),
        (Paths.wiFi, Paths.otherWiFi, true),
        (Paths.offline, Paths.wiFi, true),
        (Paths.wiFi, Paths.wiFi, false),
        (Paths.wiFi, Paths.offline, false),
        (Paths.offline, NetworkPath(isSatisfied: false, interfaces: ["en0"], gateways: []), false),
    ] as [(NetworkPath?, NetworkPath, Bool)])
    func checksAgainWhenThePathMayReachMore(_ previous: NetworkPath?, _ path: NetworkPath, _ checksAgain: Bool) {
        #expect(path.shouldCheckAgain(after: previous) == checksAgain)
    }

    @Test func listsAMacFoundBothWaysOnce() async {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        harness.discovery.macsAtRememberedAddresses = [studio]
        harness.model.becameActive()
        await harness.discovery.checks?.value
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
    }
}

/// Ways this iPhone might be on the network.
private enum Paths {
    static let offline = NetworkPath(isSatisfied: false, interfaces: [], gateways: [])
    static let cellular = NetworkPath(isSatisfied: true, interfaces: ["pdp_ip0"], gateways: [])
    static let wiFi = NetworkPath(isSatisfied: true, interfaces: ["en0", "pdp_ip0"], gateways: ["192.168.1.1"])
    /// Another Wi‑Fi network, such as an office's, on the same interface.
    static let otherWiFi = NetworkPath(isSatisfied: true, interfaces: ["en0", "pdp_ip0"], gateways: ["10.0.0.1"])
    static let wiFiAndVPN = NetworkPath(isSatisfied: true, interfaces: ["en0", "pdp_ip0", "utun4"],
                                        gateways: ["192.168.1.1"])
}
