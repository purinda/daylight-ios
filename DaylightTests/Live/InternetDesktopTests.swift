import DaylightPairing
import Foundation
import Testing
@testable import Daylight

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct InternetDesktopTests {
    private typealias Rig = ConnectionRig
    private var route: ConnectionRoute {
        .internet(AccountMac(id: Rig.studio.id, name: "Studio Mac", isOnline: true))
    }

    @Test func signedInUsesThePairingWithoutALocalAddress() async throws {
        let account = try await AccountRig.start()
        defer { account.remove() }
        let service = account.launch()
        try await service.signIn()
        let studio = Rig.pairedStudio
        let paired = PairedHost(certificate: studio.certificate, pairID: studio.pairID, hostID: studio.hostID,
                                name: studio.name, address: HostAddress(host: "studio.local", lastIPv4: nil))
        let rig = Rig(pairings: [paired], account: service)
        let session = try await rig.connect(route)
        let call = try #require(rig.dialer.calls.first)
        #expect(call.host == paired && call.address == nil)
        #expect(call.request.audio)
        session.disconnect()
        await rig.sound.untilIdle()
        #expect(rig.output.log == ["activate", "deactivate"])

        await service.signOut()
        await #expect(throws: ConnectionFailure.noPath) { _ = try await rig.connect(route) }
        #expect(rig.dialer.calls.count == 1)
    }

    @Test func anAccountListingCannotUseASunshinePairingWithTheSameID() async throws {
        let account = try await AccountRig.start()
        defer { account.remove() }
        let service = account.launch()
        try await service.signIn()
        let rig = Rig(account: service)
        rig.pairings.sunshine.insert(Rig.studioID)
        await #expect(throws: ConnectionFailure.noPath) { _ = try await rig.connect(route) }
        #expect(rig.dialer.calls.isEmpty)
    }

    @Test func expiryOfflineAndMissingPairingStopBeforeDialing() async throws {
        let account = try await AccountRig.start()
        defer { account.remove() }
        account.coordinator.accept(try account.keep(expiring: Date(timeIntervalSinceNow: 3600)))
        let service = account.launch()
        let rig = Rig(account: service)
        let unpaired = Rig(pairings: [], account: service)
        await #expect(throws: ConnectionFailure.noPath) { _ = try await unpaired.connect(route) }
        let offline = AccountMac(id: Rig.studio.id, name: "Studio Mac", isOnline: false)
        await #expect(throws: ConnectionFailure.notOnline) { _ = try await rig.connect(.internet(offline)) }
        account.clock.moveOn(by: 3601)
        await #expect(throws: ConnectionFailure.noPath) { _ = try await rig.connect(route) }
        #expect(rig.dialer.calls.isEmpty && unpaired.dialer.calls.isEmpty)
        // LAN continues to work even when an account expires.
        let desktop = try await rig.connect()
        #expect(rig.dialer.calls.first?.address != nil)
        desktop.disconnect()
    }

    @Test func rendezvousHasABoundedDeadlineAndNeverFallsBackToLAN() async throws {
        let account = try await AccountRig.start()
        defer { account.remove() }
        let service = account.launch()
        try await service.signIn()
        let rig = Rig(account: service)
        rig.dialer.holds = true
        let connecting = Task { _ = try await rig.connect(route) }
        try await rig.dialer.untilAnAttemptWaits()
        try await rig.deadline.untilItBegins()
        #expect(rig.deadline.asked == [.seconds(35)])
        rig.deadline.runOut()
        await #expect(throws: ConnectionFailure.noPath) { try await connecting.value }
        #expect(rig.dialer.givenUp == 1 && rig.dialer.calls.count == 1)
        #expect(rig.dialer.calls.first?.address == nil)
    }

    @Test func errorsUseTheInternetRecoveryMessages() async throws {
        let account = try await AccountRig.start()
        defer { account.remove() }
        let service = account.launch()
        try await service.signIn()
        let rig = Rig(account: service)
        rig.dialer.answer = .fail(.connection(.noAnswer))
        await #expect(throws: ConnectionFailure.notOnline) { _ = try await rig.connect(route) }
        rig.dialer.answer = .fail(.connection(.unreachable))
        await #expect(throws: ConnectionFailure.noPath) { _ = try await rig.connect(route) }
        rig.dialer.answer = .fail(.launch(.refused(.busy)))
        await #expect(throws: ConnectionFailure.busy) { _ = try await rig.connect(route) }
        #expect(rig.dialer.calls.count == 3)
    }
}
