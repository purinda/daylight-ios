import DaylightPairing
import Foundation
import GameStream
import Testing
@testable import Daylight

/// Finding Macs with Bonjour, at the address each paired Mac was last found
/// at, and at addresses someone enters, as `DiscoveryService` says, on
/// stand-ins for Bonjour, the checks, this device's pairings and the
/// network path. Nothing here reaches a network.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LiveDiscoveryServiceTests {
    private let studio = LiveDiscovery.studio
    private let air = LiveDiscovery.air
    private let pairedStudio = LiveDiscovery.pairedStudio
    private let pairedAir = LiveDiscovery.pairedAir
    private let studioService = LiveDiscovery.studioService
    private let airService = LiveDiscovery.airService

    /// A host that claims to be Studio Mac, but can't prove it.
    private var studioClaim: StandInChecks.Host { StandInChecks.Host(id: studio.id, name: "Studio Mac", proves: false) }
    /// This device's pairing with Studio Mac, made at an address of its own.
    private let studioAtItsAddress = LiveDiscovery.pairing(with: LiveDiscovery.studio, at: "192.168.1.20", pairID: 1)

    // MARK: Bonjour

    @Test func listsAHostBonjourFindsOnceItsCheckSaysWhatItIs() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([.studio(paired: false)])])
    }

    @Test func listsAPairedMacBonjourFindsOnceItProvesItAndSavesWhereItWasFound() async throws {
        // Studio Mac paired at an address where nothing answers now.
        let live = LiveDiscovery(pairings: [LiveDiscovery.pairing(with: studio, at: "192.168.1.20", pairID: 1)])
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        await live.roundEnds()

        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([.studio(paired: true)])])
        #expect(live.pairings.pairedHosts.map(\.address) == [HostAddress(host: "studio.local")])
        // Saved before Studio Mac was reported.
        #expect(live.reports.savedBeforeEach == [1])
    }

    @Test func reportsEachHostBonjourFindsAsSoonAsItsCheckReturns() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "air.local", with: air)
        await live.checks.hold("air.local")
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        live.browser.find(airService, at: "air.local.")
        try await live.checks.until(.held("air.local"))
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([.studio(paired: false)])])

        await live.checks.release("air.local")
        try await live.reports.until(2)
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local"), .studio(paired: false)]))
    }

    @Test func dropsAHostBonjourLosesAndCancelsItsCheck() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "air.local", with: air)
        await live.checks.hold("air.local")
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        live.browser.find(airService, at: "air.local.")
        try await live.checks.until(.held("air.local"))
        try await live.reports.until(1)

        live.browser.send(.lost(airService))
        try await live.checks.until(.cancelled("air.local"))
        live.browser.send(.lost(studioService))
        try await live.reports.until(2)
        #expect(live.reports.all == [.found([.studio(paired: false)]), .found([])])
    }

    @Test func keepsListingAHostThatMovesUntilItsCheckWhereItMovedReturns() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "studio-2.local", with: studio)
        await live.checks.hold("studio-2.local")
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)

        // Studio Mac's service resolves to another host name.
        live.browser.send(.resolved(studioService, host: "studio-2.local.", port: PairingClient.port, txt: Data([0])))
        try await live.checks.until(.held("studio-2.local"))
        #expect(live.reports.all == [.found([.studio(paired: false)])])
        await live.checks.release("studio-2.local")
        try await live.reports.until(2)
        #expect(live.reports.all.last == .found([.studio(paired: false, at: "studio-2.local")]))
        // Someone who chose it before then pairs with it where it is now.
        #expect(live.service.place(of: .studio(paired: false, at: "studio.local"))?.host == "studio-2.local")

        // Then to an address where nothing answers.
        live.browser.send(.resolved(studioService, host: "192.168.1.20", port: PairingClient.port, txt: Data([0])))
        try await live.reports.until(3)
        #expect(live.reports.all.last == .found([]))
    }

    @Test func saysLocalNetworkAccessIsDeniedUntilBonjourIsReady() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)

        live.browser.send(.denied)
        try await live.reports.until(2)
        #expect(live.reports.all.last == .localNetworkDenied)

        // Access is allowed again, and Bonjour finds Studio Mac once more.
        live.browser.send(.ready)
        try await live.reports.until(3)
        #expect(live.reports.all.last == .found([]))
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(4)
        #expect(live.reports.all.last == .found([.studio(paired: false)]))
    }

    @Test func endsAnyDenialMacsShowsOnceBonjourIsReady() async throws {
        // Macs may show a denial that it met finding a Mac at an address.
        let live = LiveDiscovery()
        live.start()
        live.browser.send(.ready)
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([])])
    }

    @Test func saysLocalNetworkAccessIsDeniedWhenBrowsingFailsForIt() async throws {
        let live = LiveDiscovery()
        live.start()
        live.browser.fail(.denied)
        try await live.reports.until(1)
        #expect(live.reports.all == [.localNetworkDenied])
    }

    @Test func dropsTheHostsBonjourFoundWhenBrowsingFails() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)

        live.browser.fail(.failed)
        try await live.reports.until(2)
        #expect(live.reports.all.last == .found([]))
    }

    @Test func listsAMacFoundBothWaysOnce() async throws {
        // One check runs at a time, so MacBook Air's check returns after
        // Bonjour's check of Studio Mac.
        let live = LiveDiscovery(pairings: [pairedStudio], checksAtOnce: 1)
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "air.local", with: air)
        live.start()
        await live.roundEnds()
        #expect(live.reports.all == [.found([.studio(paired: true)])])

        live.browser.find(studioService, at: "studio.local.")
        try await live.checks.until(.asked("studio.local", times: 2))
        live.browser.find(airService, at: "air.local.")
        try await live.reports.until(2)
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local"), .studio(paired: true)]))
    }

    // MARK: Rounds

    @Test func checksEachPairedMacWhereItWasLastFoundAsLookingStarts() async {
        let live = LiveDiscovery(pairings: [pairedStudio, pairedAir])
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        await live.roundEnds()
        #expect(live.reports.all == [.found([.studio(paired: true)])])
        #expect(Set(await live.checks.asked) == ["studio.local", "192.168.1.21"])
        #expect(live.service.rounds == 1)
    }

    @Test func savesThePairingACheckReturnsBeforeReportingTheMac() async {
        let live = LiveDiscovery(pairings: [pairedStudio])
        // Studio Mac was renamed since this device paired with it.
        await live.checks.answer(at: "studio.local", with: StandInChecks.Host(id: studio.id, name: "Studio"))
        live.start()
        await live.roundEnds()
        #expect(live.reports.all == [.found([.studio(paired: true, name: "Studio")])])
        #expect(live.pairings.saved.map(\.name) == ["Studio"])
        #expect(live.reports.savedBeforeEach == [1])
    }

    @Test func reportsEachPairedMacAsSoonAsItsCheckReturns() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio, pairedAir])
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "192.168.1.21", with: air)
        await live.checks.hold("192.168.1.21")
        live.start()
        try await live.checks.until(.held("192.168.1.21"))
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([.studio(paired: true)])])

        await live.checks.release("192.168.1.21")
        await live.roundEnds()
        #expect(live.reports.all.last == .found([.studio(paired: true), .air(paired: true)]))
    }

    @Test func runsOnlyAFewChecksAtOnce() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio, pairedAir], checksAtOnce: 1)
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "192.168.1.21", with: air)
        await live.checks.hold("studio.local")
        await live.checks.hold("192.168.1.21")
        live.start()
        // Whichever check runs first, the other waits for it.
        try await live.checks.until(.heldInAll(1))
        #expect(await live.checks.asked.count == 1)

        await live.checks.release("studio.local")
        await live.checks.release("192.168.1.21")
        await live.roundEnds()
        #expect(await live.checks.asked.count == 2)
        #expect(await live.checks.mostAtOnce == 1)
        #expect(listed(live.reports.all.last) == [.studio(paired: true), .air(paired: true)])
    }

    @Test func keepsListingAMacUntilTheRoundThatDoesNotFindItEnds() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio])
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        // The path looking started on.
        live.paths.report(LivePaths.wiFi)
        await live.roundEnds()
        #expect(live.reports.all == [.found([.studio(paired: true)])])

        // On the office network, Studio Mac doesn't answer, and its check
        // takes its time to give up.
        await live.checks.answer(at: "studio.local", with: nil)
        await live.checks.hold("studio.local")
        live.paths.report(LivePaths.otherWiFi)
        try await live.checks.until(.held("studio.local"))
        #expect(live.service.rounds == 2)
        #expect(live.reports.all.count == 1)

        await live.checks.release("studio.local")
        await live.roundEnds()
        #expect(live.reports.all.last == .found([]))
    }

    @Test func aRoundCancelledByANewerOneChangesNothing() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio, pairedAir])
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        live.paths.report(LivePaths.wiFi)
        await live.roundEnds()
        #expect(live.reports.all == [.found([.studio(paired: true)])])

        // On the office network, MacBook Air answers and Studio Mac doesn't,
        // and both checks take their time. MacBook Air's reply arrives just
        // as its check is cancelled.
        await live.checks.answer(at: "studio.local", with: nil)
        await live.checks.answer(at: "192.168.1.21", with: air)
        await live.checks.answerEvenIfCancelled(at: "192.168.1.21")
        await live.checks.hold("studio.local")
        await live.checks.hold("192.168.1.21")
        live.paths.report(LivePaths.otherWiFi)
        try await live.checks.until(.heldInAll(2))
        let cancelled = live.service.round

        // The network changes again before that round ends.
        live.paths.report(LivePaths.wiFiAndVPN)
        #expect(cancelled?.isCancelled == true)
        await cancelled?.value
        #expect(live.reports.all == [.found([.studio(paired: true)])])

        try await live.checks.until(.heldInAll(2))
        await live.checks.release("studio.local")
        await live.checks.release("192.168.1.21")
        await live.roundEnds()
        #expect(live.reports.all.last == .found([.air(paired: true)]))
    }

    @Test func checksAgainOnlyOnChangesThatMayBringAMacWithinReach() async {
        let live = LiveDiscovery(pairings: [pairedStudio])
        live.start()
        live.paths.report(LivePaths.wiFi)
        live.paths.report(LivePaths.wiFi)
        live.paths.report(LivePaths.offline)
        #expect(live.service.rounds == 1)
        live.paths.report(LivePaths.wiFi)
        #expect(live.service.rounds == 2)
        live.paths.report(LivePaths.wiFiAndVPN)
        #expect(live.service.rounds == 3)
        await live.roundEnds()
    }

    @Test func watchesTheNetworkOnlyWhileLooking() async {
        let live = LiveDiscovery(pairings: [pairedStudio])
        #expect(!live.paths.isWatched)
        live.start()
        #expect(live.paths.isWatched)
        await live.roundEnds()
        live.service.stop()
        #expect(!live.paths.isWatched)
        #expect(live.service.rounds == 1)
    }

    @Test func stoppingCancelsTheChecksAndReportsNothingMore() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio])
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "air.local", with: air)
        await live.checks.hold("studio.local")
        await live.checks.hold("air.local")
        live.start()
        live.browser.find(airService, at: "air.local.")
        try await live.checks.until(.held("studio.local"))
        try await live.checks.until(.held("air.local"))
        let round = live.service.round

        live.service.stop()
        #expect(round?.isCancelled == true)
        try await live.checks.until(.cancelled("studio.local"))
        try await live.checks.until(.cancelled("air.local"))
        await round?.value
        #expect(live.reports.all.isEmpty)
    }

    @Test func keepsWhatItFoundAcrossAStopUntilTheNextStartsRoundChecksItAgain() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio])
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "air.local", with: air)
        live.start()
        await live.roundEnds()
        live.browser.find(airService, at: "air.local.")
        try await live.reports.until(2)
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local"), .studio(paired: true)]))
        live.service.stop()

        // Back on Macs, Studio Mac no longer answers, and MacBook Air's
        // check takes its time.
        await live.checks.answer(at: "studio.local", with: nil)
        await live.checks.hold("air.local")
        live.start()
        // Both stay listed while that start's round checks them again.
        #expect(live.reports.all.count == 3)
        #expect(listed(live.reports.all.last) == [.studio(paired: true), .air(paired: false, at: "air.local")])
        // Bonjour hasn't found MacBook Air again yet, but the round looks
        // where it answered.
        try await live.checks.until(.held("air.local"))
        await live.checks.release("air.local")
        await live.roundEnds()
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local")]))
    }

    // MARK: Entered addresses

    @Test func findsWhatAnswersAtAnEnteredAddressAndChecksItEachRound() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "192.168.1.30", with: air)
        live.start()
        let mac = try await live.service.find(at: "192.168.1.30")
        #expect(mac == .air(paired: false, at: "192.168.1.30"))
        #expect(live.reports.all == [.found([.air(paired: false, at: "192.168.1.30")])])

        live.paths.report(LivePaths.wiFi)
        live.paths.report(LivePaths.otherWiFi)
        await live.roundEnds()
        #expect(await live.checks.asked == ["192.168.1.30", "192.168.1.30"])
        #expect(live.reports.all.count == 1)
    }

    @Test func findsAPairedMacAtAnEnteredAddressAsPaired() async throws {
        let live = LiveDiscovery(pairings: [pairedAir])
        await live.checks.answer(at: "192.168.1.21", with: air)
        live.start()
        await live.roundEnds()
        let mac = try await live.service.find(at: "192.168.1.21")
        #expect(mac == .air(paired: true))
        #expect(live.reports.all == [.found([.air(paired: true)])])
    }

    @Test(arguments: [HostCheckError.notFound, .failed])
    func findsNoMacWhereNoHostAnswers(_ error: HostCheckError) async {
        let live = LiveDiscovery()
        await live.checks.fail(at: "192.168.1.30", with: error)
        live.start()
        await #expect(throws: AddressFailure.noAnswer) { try await live.service.find(at: "192.168.1.30") }

        // Nor is the address checked again.
        live.paths.report(LivePaths.wiFi)
        live.paths.report(LivePaths.otherWiFi)
        await live.roundEnds()
        #expect(await live.checks.asked == ["192.168.1.30"])
        #expect(live.reports.all.isEmpty)
    }

    @Test func saysWhenLocalNetworkAccessIsDeniedAtAnEnteredAddress() async {
        let live = LiveDiscovery()
        await live.checks.fail(at: "192.168.1.30", with: .localNetworkDenied)
        live.start()
        await #expect(throws: LocalNetworkDenied()) { try await live.service.find(at: "192.168.1.30") }
        #expect(live.reports.all.isEmpty)
    }

    @Test func stopsFindingAtAnEnteredAddressWhenCancelled() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "192.168.1.30", with: air)
        await live.checks.hold("192.168.1.30")
        live.start()
        let finding = Task { try await live.service.find(at: "192.168.1.30") }
        try await live.checks.until(.held("192.168.1.30"))
        finding.cancel()
        await #expect(throws: CancellationError.self) { try await finding.value }
        #expect(live.reports.all.isEmpty)
    }

    @Test func stopsFindingAtAnEnteredAddressWhenCancelledAsTheHostAnswers() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "192.168.1.30", with: air)
        await live.checks.answerEvenIfCancelled(at: "192.168.1.30")
        await live.checks.hold("192.168.1.30")
        live.start()
        let finding = Task { try await live.service.find(at: "192.168.1.30") }
        try await live.checks.until(.held("192.168.1.30"))
        finding.cancel()
        await #expect(throws: CancellationError.self) { try await finding.value }
        #expect(live.reports.all.isEmpty)

        // Nor is the address checked again.
        live.paths.report(LivePaths.wiFi)
        live.paths.report(LivePaths.otherWiFi)
        await live.roundEnds()
        #expect(await live.checks.asked == ["192.168.1.30"])
    }

    // MARK: Claims without proof

    @Test func reportsAHostThatClaimsAPairedMacsIDApartFromTheMacsItLists() async throws {
        let live = LiveDiscovery(pairings: [studioAtItsAddress])
        // It gives a name of its own with Studio Mac's ID.
        await live.checks.answer(at: "other.local",
                                 with: StandInChecks.Host(id: studio.id, name: "Other", proves: false))
        await live.checks.answer(at: "air.local", with: air)
        live.start()
        await live.roundEnds()

        live.browser.find(studioService, at: "other.local.")
        try await live.reports.until(1)
        live.browser.find(airService, at: "air.local.")
        try await live.reports.until(2)
        // Neither as Studio Mac, nor as a Mac to pair with.
        #expect(live.reports.all == [.found([]), .found([.air(paired: false, at: "air.local")])])
        #expect(live.reports.unverified == [[.studio(at: "other.local", name: "Other")],
                                            [.studio(at: "other.local", name: "Other")]])
        #expect(live.reports.unverified.last?.first?.toPairAgain
                == .studio(paired: false, at: "other.local", name: "Other"))
        // Studio Mac's name and address stay as they were.
        #expect(live.pairings.saved.isEmpty && live.pairings.pairedHosts == [studioAtItsAddress])

        // It's gone once it no longer answers.
        live.browser.send(.lost(studioService))
        try await live.reports.until(3)
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local")]))
        #expect(live.reports.unverified.last == [])
    }

    @Test func hidesAClaimWhileTheMacProvesItselfOnThisNetwork() async throws {
        let live = LiveDiscovery(pairings: [studioAtItsAddress], checksAtOnce: 1)
        await live.checks.answer(at: "192.168.1.20", with: studio)
        await live.checks.answer(at: "other.local", with: studioClaim)
        await live.checks.answer(at: "air.local", with: air)
        live.start()
        live.paths.report(LivePaths.wiFi)
        await live.roundEnds()

        // One check runs at a time, so MacBook Air's returns after the
        // claim's.
        live.browser.find(studioService, at: "other.local.")
        try await live.checks.until(.asked("other.local"))
        live.browser.find(airService, at: "air.local.")
        try await live.reports.until(2)
        let studioMac = NearbyMac.studio(paired: true, at: "192.168.1.20")
        #expect(live.reports.all == [.found([studioMac]), .found([.air(paired: false, at: "air.local"), studioMac])])
        #expect(live.reports.unverified == [[], []])
        #expect(live.pairings.pairedHosts == [studioAtItsAddress])

        // Studio Mac no longer answers, so the claim is reported.
        await live.checks.answer(at: "192.168.1.20", with: nil)
        live.paths.report(LivePaths.otherWiFi)
        await live.roundEnds()
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local")]))
        #expect(live.reports.unverified.last == [.studio(at: "other.local")])

        // Studio Mac answers again, so it isn't.
        await live.checks.answer(at: "192.168.1.20", with: studio)
        live.paths.report(LivePaths.wiFi)
        await live.roundEnds()
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local"), studioMac]))
        #expect(live.reports.unverified.last == [])
        #expect(live.pairings.pairedHosts == [studioAtItsAddress])
        // Someone who chose the claim before then still pairs with it, and
        // not with Studio Mac.
        #expect(live.service.place(of: .studio(paired: false, at: "other.local"))?.host == "other.local")
    }

    @Test func reportsTheFirstOfTwoClaimsUntilItIsGone() async throws {
        let live = LiveDiscovery(pairings: [studioAtItsAddress], checksAtOnce: 1)
        await live.checks.answer(at: "first.local", with: studioClaim)
        await live.checks.answer(at: "second.local", with: studioClaim)
        await live.checks.answer(at: "air.local", with: air)
        live.start()
        await live.roundEnds()
        live.browser.find(studioService, at: "first.local.")
        try await live.reports.until(1)

        // The other comes first in Bonjour's order, by name. One check runs
        // at a time, so MacBook Air's returns after its.
        live.browser.find(BonjourService(name: "A Studio Mac", interface: 1), at: "second.local.")
        try await live.checks.until(.asked("second.local"))
        live.browser.find(airService, at: "air.local.")
        try await live.reports.until(2)
        #expect(live.reports.unverified == [[.studio(at: "first.local")], [.studio(at: "first.local")]])
        let first = UnverifiedMac.studio(at: "first.local").toPairAgain
        #expect(live.service.place(of: first)?.host == "first.local")

        live.browser.send(.lost(studioService))
        try await live.reports.until(3)
        #expect(live.reports.unverified.last == [.studio(at: "second.local")])
        // Someone who chose the first doesn't pair with the second.
        #expect(live.service.place(of: first) == nil)
    }

    @Test func reportsNoClaimWhileLocalNetworkAccessIsDenied() async throws {
        let live = LiveDiscovery(pairings: [studioAtItsAddress])
        await live.checks.answer(at: "studio.local", with: studioClaim)
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)
        // Looking again, a round finds it, and Bonjour hasn't yet.
        live.service.stop()
        live.start()
        await live.roundEnds()
        live.browser.send(.denied)
        try await live.reports.until(3)
        #expect(live.reports.all == [.found([]), .found([]), .localNetworkDenied])
        #expect(live.reports.unverified == [[.studio(at: "studio.local")], [.studio(at: "studio.local")], []])
    }

    @Test func keepsAClaimAcrossAStopUntilTheNextStartsRoundChecksItAgain() async throws {
        let live = LiveDiscovery(pairings: [studioAtItsAddress])
        await live.checks.answer(at: "studio.local", with: studioClaim)
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)
        live.service.stop()

        live.start()
        #expect(live.reports.all == [.found([]), .found([])])
        #expect(live.reports.unverified.last == [.studio(at: "studio.local")])
        await live.checks.answer(at: "studio.local", with: nil)
        live.paths.report(LivePaths.wiFi)
        live.paths.report(LivePaths.otherWiFi)
        await live.roundEnds()
        #expect(live.reports.unverified.last == [])
    }

    @Test func listsAClaimAsAMacToPairWithOnceThePairingIsRemoved() async throws {
        let live = LiveDiscovery(pairings: [studioAtItsAddress])
        await live.checks.answer(at: "studio.local", with: studioClaim)
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)
        live.pairings.pairedHosts = []
        live.service.pairingRemoved(studio.id)
        #expect(live.reports.all == [.found([]), .found([.studio(paired: false)])])
        #expect(live.reports.unverified.last == [])
    }

    @Test func findsNoMacAtAnAddressWhereAHostClaimsAPairedMacsIDWithoutProvingIt() async {
        let live = LiveDiscovery(pairings: [pairedStudio])
        await live.checks.answer(at: "192.168.1.20", with: studioClaim)
        live.start()
        await live.roundEnds()
        await #expect(throws: AddressFailure.noAnswer) { try await live.service.find(at: "192.168.1.20") }
        #expect(live.reports.all.isEmpty && live.service.unverified.isEmpty)
        #expect(live.pairings.pairedHosts == [pairedStudio])
    }

    @Test func doesNotTakeAPairingMadeBeforeACheckAsProofOfWhatAnswers() async throws {
        let live = LiveDiscovery()
        live.start()
        try live.pairings.save(pairedStudio)
        live.service.pairingMade(pairedStudio)
        // Since then, what answers where Studio Mac paired claims to be it,
        // but can't prove it.
        await live.checks.answer(at: "studio.local", with: studioClaim)
        await #expect(throws: AddressFailure.noAnswer) { try await live.service.find(at: "studio.local") }
        #expect(live.reports.all.isEmpty)
    }

    // MARK: Pairing

    @Test func listsAMacJustPairedAsPairedWhereItPaired() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.reports.until(1)

        // Pairing saves the pairing it made at studio.local, then says so.
        try live.pairings.save(pairedStudio)
        live.service.pairingMade(pairedStudio)
        #expect(live.reports.all == [.found([.studio(paired: false)]), .found([.studio(paired: true)])])
    }

    @Test func listsAMacPairedWhileItsCheckRanAsPaired() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.hold("studio.local")
        live.start()
        live.browser.find(studioService, at: "studio.local.")
        try await live.checks.until(.held("studio.local"))

        try live.pairings.save(pairedStudio)
        live.service.pairingMade(pairedStudio)
        await live.checks.release("studio.local")
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([.studio(paired: true)])])
    }

    @Test func listsAMacPairedAgainWhileItsCheckRanAsPaired() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio])
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.hold("studio.local")
        live.start()
        try await live.checks.until(.held("studio.local"))

        // The check proves the pairing that pairing again replaces.
        let pairedAgain = LiveDiscovery.pairing(with: studio, at: "studio.local", pairID: 9)
        try live.pairings.save(pairedAgain)
        live.service.pairingMade(pairedAgain)
        await live.checks.release("studio.local")
        await live.roundEnds()
        #expect(live.reports.all == [.found([.studio(paired: true)])])
        #expect(live.pairings.pairedHosts == [pairedAgain])
    }

    @Test func pairsAgainWhereTheClaimAnsweredAndKeepsThePairingUntilThen() async throws {
        let live = LiveDiscovery(pairings: [studioAtItsAddress])
        await live.checks.answer(at: "studio.local", with: studioClaim)
        live.start()
        // It answered on a pairing port of its own.
        live.browser.send(.found(studioService),
                          .resolved(studioService, host: "studio.local.", port: 47990, txt: Data([0])))
        try await live.reports.until(1)

        let client = StandInHostPairing()
        let made = PairedHost(certificate: Data("New".utf8), pairID: Data([9]), hostID: studio.id, name: "Studio Mac",
                              address: HostAddress(host: "studio.local", port: 47990))
        let pairing = LivePairingService(client: client, sunshine: StandInSunshine(), store: live.pairings, discovery: live.service,
                                         nameOnMacs: "Device 1A2B3C4D")
        let mac = try #require(live.service.unverified.first).toPairAgain

        // The first try is declined, and changes nothing.
        await client.fail(with: .declined)
        await #expect(throws: PairingFailure.declined) { try await pairing.pair(pairing.begin(with: mac)) }
        #expect(live.pairings.pairedHosts == [studioAtItsAddress])
        #expect(live.reports.all.count == 1)

        await client.pair(as: made)
        _ = try await pairing.pair(pairing.begin(with: mac))
        let sent = await client.requests
        #expect(sent.map(\.host) == ["studio.local", "studio.local"] && sent.map(\.port) == [47990, 47990])
        #expect(live.pairings.pairedHosts == [made])
        #expect(live.reports.all == [.found([]), .found([.studio(paired: true, port: 47990)])])
        #expect(live.reports.unverified.last == [])
    }

    @Test func listsAMacPairedAgainOnlyWhereItPaired() async throws {
        // Studio Mac proves its pairing at its address just before a claim
        // at studio.local pairs in its place. One check runs at a time, so
        // MacBook Air's returns after the claim's.
        let live = LiveDiscovery(pairings: [studioAtItsAddress], checksAtOnce: 1)
        await live.checks.answer(at: "192.168.1.20", with: studio)
        await live.checks.answer(at: "studio.local", with: studioClaim)
        await live.checks.answer(at: "air.local", with: air)
        live.start()
        await live.roundEnds()
        live.browser.find(studioService, at: "studio.local.")
        try await live.checks.until(.asked("studio.local"))
        live.browser.find(airService, at: "air.local.")
        try await live.reports.until(2)

        let pairedAgain = LiveDiscovery.pairing(with: studio, at: "studio.local", pairID: 9)
        try live.pairings.save(pairedAgain)
        live.service.pairingMade(pairedAgain)
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local"), .studio(paired: true)]))
        #expect(live.reports.unverified.last == [])

        // What proved the earlier pairing only claims the ID now.
        live.browser.send(.lost(studioService))
        try await live.reports.until(4)
        #expect(live.reports.all.last == .found([.air(paired: false, at: "air.local")]))
        #expect(live.reports.unverified.last == [.studio(at: "192.168.1.20")])
    }

    @Test func listsAMacWhosePairingWasRemovedAsOneToPairWith() async {
        let live = LiveDiscovery(pairings: [pairedStudio])
        await live.checks.answer(at: "studio.local", with: studio)
        live.start()
        await live.roundEnds()

        live.pairings.pairedHosts = []
        live.service.pairingRemoved(studio.id)
        #expect(live.reports.all == [.found([.studio(paired: true)]), .found([.studio(paired: false)])])
    }

    @Test func neverSavesAPairingRemovedWhileItsCheckRan() async throws {
        let live = LiveDiscovery(pairings: [pairedStudio])
        // Studio Mac was renamed, so the check that proves it returns a
        // pairing to save.
        await live.checks.answer(at: "studio.local", with: StandInChecks.Host(id: studio.id, name: "Studio"))
        await live.checks.hold("studio.local")
        live.start()
        try await live.checks.until(.held("studio.local"))

        live.pairings.pairedHosts = []
        live.service.pairingRemoved(studio.id)
        await live.checks.release("studio.local")
        await live.roundEnds()
        #expect(live.pairings.saved.isEmpty)
        #expect(live.pairings.pairedHosts.isEmpty)
        #expect(live.reports.all == [.found([.studio(paired: false, name: "Studio")])])
    }

    @Test func listsAPairedMacAsItProvedItselfEvenIfItsPairingCantBeSaved() async {
        let live = LiveDiscovery(pairings: [pairedStudio])
        live.pairings.refusesToSave = true
        // Studio Mac was renamed, so the check that proves it returns a
        // pairing to save.
        await live.checks.answer(at: "studio.local", with: StandInChecks.Host(id: studio.id, name: "Studio"))
        live.start()
        await live.roundEnds()
        #expect(live.reports.all == [.found([.studio(paired: true, name: "Studio")])])
        #expect(live.pairings.pairedHosts == [pairedStudio])
    }

    // MARK: Sunshine

    @Test func listsAComputerRunningSunshineAmongTheMacsAsWhatItIs() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "linux-pc.local", with: linux)
        live.start()
        live.browser.find(BonjourService(name: "Linux PC", interface: 1), at: "linux-pc.local.")
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([linuxPC(paired: false)])])

        // Enter Address finds it the same way.
        #expect(try await live.service.find(at: "linux-pc.local") == linuxPC(paired: false))
    }

    @Test func listsAPairedComputerRunningSunshineWhereItProvesItself() async {
        let live = LiveDiscovery(pairings: [PairedHost(.linux)])
        live.pairings.sunshine = [PairedComputer.linuxID]
        await live.checks.answer(at: "linux-pc.local", with: linux)
        live.start()
        await live.roundEnds()
        #expect(live.reports.all == [.found([linuxPC(paired: true)])])
    }

    @Test func offersToPairAgainWithASunshineComputerThatNoLongerProvesItself() async throws {
        let live = LiveDiscovery(pairings: [PairedHost(.linux)])
        live.pairings.sunshine = [PairedComputer.linuxID]
        await live.checks.answer(at: "linux-pc.local",
                                 with: StandInChecks.Host(id: PairedComputer.linuxID, name: "Linux PC", proves: false,
                                                          kind: .sunshine))
        live.start()
        live.browser.find(BonjourService(name: "Linux PC", interface: 1), at: "linux-pc.local.")
        try await live.reports.until(1)
        #expect(live.reports.all == [.found([])])
        #expect(live.service.unverified.map(\.toPairAgain) == [linuxPC(paired: false)])
    }

    private let linux = StandInChecks.Host(id: PairedComputer.linuxID, name: "Linux PC", kind: .sunshine)

    private func linuxPC(paired: Bool) -> NearbyMac {
        NearbyMac(id: MacID(host: PairedComputer.linuxID), name: "Linux PC", hostName: "linux-pc.local",
                  isPaired: paired, kind: .sunshine)
    }

    // MARK: Where Macs answered

    @Test func tellsPairingWhereEachMacItListsAnswered() async throws {
        let live = LiveDiscovery(pairings: [pairedAir])
        await live.checks.answer(at: "studio.local", with: studio)
        await live.checks.answer(at: "192.168.1.21", with: air)
        live.start()
        // Bonjour found Studio Mac on a pairing port of its own.
        live.browser.send(.found(studioService),
                          .resolved(studioService, host: "studio.local.", port: 47990, txt: Data([0])))
        try await live.reports.until(2)
        #expect(listed(live.reports.all.last) == [.studio(paired: false, port: 47990), .air(paired: true)])

        let studioPlace = try #require(live.service.place(of: .studio(paired: false)))
        #expect(studioPlace.host == "studio.local" && studioPlace.port == 47990)
        let airPlace = try #require(live.service.place(of: .air(paired: true)))
        #expect(airPlace.host == "192.168.1.21" && airPlace.port == PairingClient.port)
        let unknown = NearbyMac(id: MacID(host: UUID()), name: "Studio Mac", hostName: "studio.local")
        #expect(live.service.place(of: unknown) == nil)
    }

    @Test func tellsPairingWhereAMacAnsweredAtAnEnteredAddress() async throws {
        let live = LiveDiscovery()
        await live.checks.answer(at: "192.168.1.30", with: air)
        live.start()
        _ = try await live.service.find(at: "192.168.1.30")
        let place = try #require(live.service.place(of: .air(paired: false, at: "192.168.1.30")))
        #expect(place.host == "192.168.1.30" && place.port == PairingClient.port)
    }

    /// The Macs `update` lists, in any order, or nil if it doesn't list any.
    /// Each Mac is listed once.
    private func listed(_ update: DiscoveryUpdate?) -> Set<NearbyMac>? {
        guard case .found(let macs) = update, Set(macs).count == macs.count else { return nil }
        return Set(macs)
    }
}

private extension UnverifiedMac {
    /// A computer that claims to be Studio Mac, as discovery reports it.
    static func studio(at hostName: String, name: String = "Studio Mac") -> UnverifiedMac {
        UnverifiedMac(id: MacID(host: LiveDiscovery.studio.id), name: name, hostName: hostName)
    }
}

private extension NearbyMac {
    /// Studio Mac as discovery reports it.
    static func studio(paired: Bool, at hostName: String = "studio.local", name: String = "Studio Mac",
                       port: UInt16 = PairingClient.port) -> NearbyMac {
        NearbyMac(id: MacID(host: LiveDiscovery.studio.id), name: name, hostName: hostName, isPaired: paired,
                  port: port)
    }

    /// MacBook Air as discovery reports it.
    static func air(paired: Bool, at hostName: String = "192.168.1.21") -> NearbyMac {
        NearbyMac(id: MacID(host: LiveDiscovery.air.id), name: "MacBook Air", hostName: hostName, isPaired: paired)
    }
}

/// Ways this iPhone might be on the network.
private enum LivePaths {
    static let offline = NetworkPath(isSatisfied: false, interfaces: [], gateways: [])
    static let wiFi = NetworkPath(isSatisfied: true, interfaces: ["en0", "pdp_ip0"], gateways: ["192.168.1.1"])
    /// Another Wi‑Fi network, such as an office's, on the same interface.
    static let otherWiFi = NetworkPath(isSatisfied: true, interfaces: ["en0", "pdp_ip0"], gateways: ["10.0.0.1"])
    static let wiFiAndVPN = NetworkPath(isSatisfied: true, interfaces: ["en0", "pdp_ip0", "utun4"],
                                        gateways: ["192.168.1.1"])
}
