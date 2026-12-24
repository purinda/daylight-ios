import DaylightAccount
import Foundation
import Testing
@testable import Daylight
@testable import DaylightAccount

/// The Macs on the account, as the live account service reports them from a
/// stand-in for Daylight's account service on 127.0.0.1. The account and
/// its Macs are made up, and nothing reaches the internet. The ten seconds
/// between two lists end when a test says.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LiveAccountMacsTests {
    private let studio = (id: UUID(uuidString: "5E0C6F2A-1B7D-4C3E-9A8F-0D1E2F3A4B5C")!, name: "Studio Mac")
    private let air = (id: UUID(uuidString: "A1B2C3D4-E5F6-4A7B-8C9D-0E1F2A3B4C5D")!, name: "MacBook Air")
    private let reports = Reports<AccountMacsUpdate>()

    private var studioMac: AccountMac { AccountMac(id: MacID(host: studio.id), name: "Studio Mac", isOnline: true) }
    private var airMac: AccountMac { AccountMac(id: MacID(host: air.id), name: "MacBook Air", isOnline: true) }

    /// A device that has signed in, with the Studio Mac hosting.
    private func signedIn() async throws -> (rig: AccountRig, service: LiveAccountService) {
        let rig = try await AccountRig.start()
        rig.coordinator.hosts = [studio]
        let service = rig.launch()
        try await service.signIn()
        return (rig, service)
    }

    // MARK: Listing

    @Test func listsTheMacsThatAreHosting() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.hosts = [studio, air]
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac, airMac]))

        // A Mac has the identity it's paired under, so it's listed once.
        #expect(studioMac.id == MacID("5E0C6F2A-1B7D-4C3E-9A8F-0D1E2F3A4B5C"))
        // The session goes in the request's header, never in its address.
        let token = try #require(try rig.vault.session()).token.value
        let asked = try #require(rig.coordinator.requests(on: .hosts).first)
        #expect(asked.token == token && asked.target == "/v1/hosts")
    }

    @Test func listsNoMacsWhenNoneIsHosting() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.hosts = []
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([]))
    }

    @Test func asksAgainEveryTenSecondsAndReportsOnlyAChange() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        try await rig.pauses.untilAListWaits()
        #expect(rig.pauses.asked == [.seconds(10)])

        // The same list again is no news.
        rig.pauses.end()
        try await rig.pauses.untilAListWaits()
        #expect(rig.coordinator.requests(on: .hosts).count == 2 && reports.count == 1)

        rig.coordinator.hosts = [studio, air]
        rig.pauses.end()
        #expect(try await reports.next() == .macs([studioMac, airMac]))
        rig.coordinator.hosts = []
        try await rig.pauses.untilAListWaits()
        rig.pauses.end()
        #expect(try await reports.next() == .macs([]))
        #expect(rig.coordinator.requests(on: .hosts).count == 4 && reports.count == 3)
    }

    // MARK: A list that can't be loaded

    @Test(arguments: [LoopbackCoordinator.Fault.status(500), .status(403), .status(429)])
    func saysThatTheListCantBeLoadedAndGoesOnAsking(_ fault: LoopbackCoordinator.Fault) async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.hosts, with: fault)
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .unavailable)

        // One attempt each time: the next comes ten seconds later.
        try await rig.pauses.untilAListWaits()
        #expect(rig.coordinator.requests(on: .hosts).count == 1)
        rig.pauses.end()
        #expect(try await reports.next() == .macs([studioMac]))
        #expect(service.isSignedIn)
    }

    @Test func saysThatTheListCantBeLoadedWhileTheConnectionKeepsClosing() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        // The system tries a few times by itself before it gives up.
        rig.coordinator.keepFailing(.hosts, with: .hangUp)
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .unavailable)

        try await rig.pauses.untilAListWaits()
        rig.coordinator.stopFailing(.hosts)
        rig.pauses.end()
        #expect(try await reports.next() == .macs([studioMac]))
    }

    @Test func saysThatTheListCantBeLoadedWhenNothingAnswers() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.stop()
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .unavailable)
    }

    @Test func aListThatCantBeReadCantBeLoaded() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        // The service never lists a Mac twice.
        rig.coordinator.hosts = [studio, studio]
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .unavailable)
    }

    @Test func tryAgainAsksAtOnceAndAnswersEvenIfNothingChanged() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.keepFailing(.hosts, with: .status(503))
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .unavailable)
        try await rig.pauses.untilAListWaits()

        // The pause hasn't ended, and the answer is the same as before. The
        // app still hears it, since it shows that it's trying.
        service.retryMacs()
        #expect(try await reports.next() == .unavailable)
        #expect(rig.coordinator.requests(on: .hosts).count == 2)

        rig.coordinator.stopFailing(.hosts)
        service.retryMacs()
        #expect(try await reports.next() == .macs([studioMac]))
        #expect(rig.coordinator.requests(on: .hosts).count == 3 && reports.count == 3)
    }

    @Test func tryAgainWhileAnAnswerIsOnItsWayReportsOnlyTheNewAnswer() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        // The first answer would say that the service is busy, but it's
        // still on its way when the person asks again.
        rig.coordinator.fail(.hosts, with: .status(503))
        rig.coordinator.gate(.hosts).holds = true
        service.watchMacs(reports.report)
        await rig.coordinator.gate(.hosts).untilSomeoneWaits()
        service.retryMacs()

        // Giving up the first request is no answer, and neither is what the
        // service says to it later, which has come by the next turn.
        #expect(try await reports.next() == .macs([studioMac]))
        rig.coordinator.gate(.hosts).holds = false
        rig.coordinator.gate(.hosts).letGo()
        try await rig.pauses.untilAListWaits()
        rig.pauses.end()
        try await rig.pauses.untilAListWaits()
        #expect(reports.count == 1 && rig.pauses.asked == [.seconds(10), .seconds(10)])
        #expect(rig.coordinator.requests(on: .hosts).count == 3)
    }

    @Test func tryAgainDoesNothingUnlessTheListIsWatched() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        service.retryMacs()
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        #expect(rig.coordinator.requests(on: .hosts).count == 1)
    }

    // MARK: A session that has ended

    @Test func aSessionTheServiceRefusesEndsTheListAndStaysOnThisDevice() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        let session = try #require(try rig.vault.session())
        // As when the session ended at the service.
        rig.coordinator.endSessions()
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .expired)

        // The session is kept, so that the app still says so the next time
        // it starts.
        #expect(service.isSignedIn && rig.launch().isSignedIn)
        #expect(try rig.vault.session() == session)

        // Nothing is asked again by itself, not even by the time that
        // another launch has asked and been refused too.
        let next = rig.launch()
        let later = Reports<AccountMacsUpdate>()
        next.watchMacs(later.report)
        #expect(try await later.next() == .expired)
        #expect(rig.pauses.asked.isEmpty && rig.coordinator.requests(on: .hosts).count == 2)
        #expect(reports.count == 1)
    }

    @Test func asksTheServiceAfreshEachTimeTheListIsWatched() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        // A refusal that doesn't last, as from something in front of the
        // service.
        rig.coordinator.fail(.hosts, with: .status(401), .status(401))
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .expired)
        service.stopWatchingMacs()

        let again = Reports<AccountMacsUpdate>()
        service.watchMacs(again.report)
        #expect(try await again.next() == .expired)
        service.stopWatchingMacs()

        // The last answer isn't repeated: the service is asked, and accepts.
        let later = Reports<AccountMacsUpdate>()
        service.watchMacs(later.report)
        #expect(try await later.next() == .macs([studioMac]))
        #expect(rig.coordinator.requests(on: .hosts).count == 3)
        #expect(reports.count == 1 && again.count == 1 && later.count == 1)
    }

    @Test func tryAgainAfterTheListEndedAsksTheServiceAgain() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.hosts, with: .status(401))
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .expired)
        service.retryMacs()
        #expect(try await reports.next() == .macs([studioMac]))
    }

    @Test func aSessionPastItsOwnEndIsNeverSent() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.coordinator.accept(try rig.keep(expiring: Date(timeIntervalSinceNow: -1)))
        let service = rig.launch()
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .expired)
        #expect(rig.coordinator.requests.isEmpty && service.isSignedIn)
    }

    @Test func aSessionThatExpiresWhileItsListIsWatchedEndsTheList() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.coordinator.hosts = [studio]
        rig.coordinator.accept(try rig.keep(expiring: Date(timeIntervalSinceNow: 3600)))
        let service = rig.launch()
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        try await rig.pauses.untilAListWaits()

        // Over an hour later, the next turn finds the session past its end.
        rig.clock.moveOn(by: 3601)
        rig.pauses.end()
        #expect(try await reports.next() == .expired)
        #expect(rig.coordinator.requests(on: .hosts).count == 1 && service.isSignedIn)
    }

    @Test func aRefusedConnectionExpiresOnlyTheAccountThatRequestedIt() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        let old = try #require(service.connectionDirectory())
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        try await rig.pauses.untilAListWaits()
        rig.coordinator.endSessions()
        await #expect(throws: AccountError.httpStatus(401)) { _ = try await old.hosts() }
        #expect(try await reports.next() == .expired)

        try await service.signIn()
        let next = Reports<AccountMacsUpdate>()
        service.watchMacs(next.report)
        #expect(try await next.next() == .macs([studioMac]))
        try await rig.pauses.untilAListWaits()
        // A late response about the first token cannot end the new login.
        await #expect(throws: AccountError.httpStatus(401)) { _ = try await old.hosts() }
        await mainActorCatchesUp()
        #expect(next.count == 1)
        #expect(try await service.connectionDirectory()?.hosts().count == 1)
    }

    @Test func withoutASessionTheListSaysThatItHasEnded() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.launch().watchMacs(reports.report)
        #expect(reports.count == 1)
        #expect(try await reports.next() == .expired)
        #expect(rig.coordinator.requests.isEmpty)
    }

    @Test func aListThatEndedBecauseTheAccountWasDeletedLeavesTheDeletionToTell() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        // The deletion's answer was lost, and the service couldn't be asked.
        rig.coordinator.fail(.delete, with: .hangUp)
        rig.coordinator.keepFailing(.session, with: .hangUp)
        #expect(try await service.deleteAccount {} == .unconfirmed)
        // The account went all the same, and its sessions with it.
        rig.coordinator.endSessions()
        rig.coordinator.stopFailing(.session)
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .expired)

        // The session and the unconfirmed deletion are kept, so that the
        // check can still tell that the account is gone.
        #expect(service.isSignedIn && service.hasUnconfirmedDeletion)
        #expect(await service.checkDeletion() == .deleted)
        #expect(!service.isSignedIn)
    }

    // MARK: Stopping

    @Test func stoppingEndsTheReports() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.gate(.hosts).holds = true
        service.watchMacs(reports.report)
        await rig.coordinator.gate(.hosts).untilSomeoneWaits()
        service.stopWatchingMacs()
        rig.coordinator.gate(.hosts).holds = false
        rig.coordinator.gate(.hosts).letGo()

        // The list that was stopped hears nothing, however late its answer
        // comes. By the time another launch has asked and been answered,
        // it would have come.
        let next = rig.launch()
        let later = Reports<AccountMacsUpdate>()
        next.watchMacs(later.report)
        #expect(try await later.next() == .macs([studioMac]))
        #expect(reports.count == 0)

        // Watching again gets an answer of its own.
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
    }

    @Test func watchingAgainTakesThePlaceOfTheListBefore() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        try await rig.pauses.untilAListWaits()

        let later = Reports<AccountMacsUpdate>()
        rig.coordinator.hosts = [air]
        service.watchMacs(later.report)
        #expect(try await later.next() == .macs([airMac]))
        try await rig.pauses.untilAListWaits()
        // One list waits for its turn, not two.
        rig.pauses.end()
        try await rig.pauses.untilAListWaits()
        #expect(rig.coordinator.requests(on: .hosts).count == 3 && reports.count == 1)
    }

    @Test func signingOutEndsTheList() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        try await rig.pauses.untilAListWaits()
        await service.signOut()
        rig.pauses.end()

        // Signing in again goes to the service and back twice. A list that
        // was still asking would have been refused by then, and said so.
        try await service.signIn()
        #expect(rig.coordinator.requests(on: .hosts).count == 1 && reports.count == 1)
        // Try Again has no list to ask for.
        service.retryMacs()
        let later = Reports<AccountMacsUpdate>()
        service.watchMacs(later.report)
        #expect(try await later.next() == .macs([studioMac]))
        #expect(rig.coordinator.requests(on: .hosts).count == 2)
    }

    @Test func deletingTheAccountEndsTheList() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        try await rig.pauses.untilAListWaits()
        #expect(try await service.deleteAccount {} == .deleted)
        rig.pauses.end()

        try await service.signIn()
        #expect(rig.coordinator.requests(on: .hosts).count == 1 && reports.count == 1)
    }

    @Test func signingInAgainListsWithTheNewSession() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.coordinator.hosts = [studio]
        let expired = try rig.keep(expiring: Date(timeIntervalSinceNow: -60))
        let service = rig.launch()
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .expired)

        try await service.signIn()
        service.watchMacs(reports.report)
        #expect(try await reports.next() == .macs([studioMac]))
        let asked = try #require(rig.coordinator.requests(on: .hosts).first)
        let session = try #require(try rig.vault.session())
        #expect(session != expired && asked.token == session.token.value)
    }

    // MARK: The app's service

    @Test func isTheAppsAccountService() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service: any AccountService = rig.launch()
        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
    }
}
