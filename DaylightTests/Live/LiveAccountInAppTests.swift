import Foundation
import Observation
import Testing
@testable import Daylight

/// The app's own model on the live account service, so that the two are
/// tried together: what the person sees for what Daylight's account service
/// does. The service is a stand-in on 127.0.0.1 with a made-up account,
/// Apple's sheet is a stand-in too, and everything else is the app's fakes.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LiveAccountInAppTests {
    private let studio = (id: UUID(uuidString: "5E0C6F2A-1B7D-4C3E-9A8F-0D1E2F3A4B5C")!, name: "Studio Mac")
    private var studioMac: AccountMac { AccountMac(id: MacID(host: studio.id), name: "Studio Mac", isOnline: true) }

    /// The app as it starts, in front, on the account service of `rig`.
    private func app(on rig: AccountRig) -> AppModel {
        let pairing = FakePairingService()
        let model = AppModel(device: .iPhone, discovery: FakeDiscoveryService(pairing: pairing), pairing: pairing,
                             account: rig.launch(), connections: FakeConnectionService(),
                             preferences: FakePreferences(), clipboard: FakeClipboard(),
                             networkPaths: FakeNetworkPaths(),
                             timing: Timing(sleep: { _ in try await suspendUntilCancelled() }))
        model.becameActive()
        return model
    }

    /// The app, signed in, with the Studio Mac hosting and listed.
    private func signedIn() async throws -> (rig: AccountRig, model: AppModel) {
        let rig = try await AccountRig.start()
        rig.coordinator.hosts = [studio]
        let model = app(on: rig)
        await model.signIn()
        try await until { model.accountMacs == .loaded([studioMac]) }
        return (rig, model)
    }

    /// Returns once `holds`, looking again each time the model changes. It
    /// throws once the test's time is up.
    private func until(_ holds: @escaping @MainActor () -> Bool) async throws {
        while !holds() {
            let changed = Promise<Void>()
            withObservationTracking { _ = holds() } onChange: { Task { @MainActor in changed.fulfil(()) } }
            try await changed.value
        }
    }

    @Test func signingInShowsTheMacsOnTheAccount() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        #expect(model.account == .signedIn && model.accountAlert == nil)
        #expect(model.deletionStage == .idle)
    }

    @Test func closingApplesSheetSaysNothing() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.sheet.outcome = .failure(.cancelled)
        let model = app(on: rig)
        await model.signIn()
        #expect(model.account == .signedOut && model.accountAlert == nil)
    }

    @Test func aServiceThatCantBeReachedSaysThatSigningInFailed() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.coordinator.stop()
        let model = app(on: rig)
        await model.signIn()
        #expect(model.account == .signedOut && model.accountAlert?.notice == .signInFailed)
    }

    @Test func signingOutEndsTheSessionAtTheService() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        await model.signOut()
        #expect(model.account == .signedOut && model.accountAlert == nil)
        #expect(rig.coordinator.sessions.isEmpty)
        #expect(app(on: rig).account == .signedOut)
    }

    @Test func aSessionThatEndedSaysSoNowAndTheNextTimeTheAppStarts() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.endSessions()
        try await rig.pauses.untilAListWaits()
        rig.pauses.end()
        try await until { model.account == .expired }
        model.movedToBackground()

        // The app starts as signed in, and finds out again.
        let next = app(on: rig)
        try await until { next.account == .expired }
        #expect(next.accountAlert == nil)

        // Signing in again brings the Macs back.
        await next.signIn()
        try await until { next.accountMacs == .loaded([studioMac]) }
        #expect(next.account == .signedIn)
    }

    @Test func aListThatCantBeLoadedComesBackOnTryAgain() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.keepFailing(.hosts, with: .status(503))
        try await rig.pauses.untilAListWaits()
        rig.pauses.end()
        try await until { model.accountMacs == .unavailable(retrying: false) }

        rig.coordinator.stopFailing(.hosts)
        model.retryAccountMacs()
        #expect(model.accountMacs == .unavailable(retrying: true))
        try await until { model.accountMacs == .loaded([studioMac]) }
        #expect(model.account == .signedIn)
    }

    @Test func deletingTheAccountSignsOut() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        await model.deleteAccount()

        #expect(model.account == .signedOut && model.deletionStage == .idle && model.accountAlert == nil)
        #expect(rig.coordinator.sessions.isEmpty)
        #expect(app(on: rig).account == .signedOut)
    }

    @Test func confirmingWithAnotherAppleAccountSaysThatNothingWasDeleted() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        rig.sheet.outcome = .success(LoopbackCoordinator.otherCode)
        await model.deleteAccount()

        #expect(model.accountAlert?.notice == .deleteConfirmedWithDifferentAccount)
        #expect(model.account == .signedIn && model.deletionStage == .idle)
        #expect(rig.coordinator.sessions.count == 1)
    }

    @Test func deletingWhenTheSessionHasEndedSaysThatThisDeviceIsNoLongerSignedIn() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.endSessions()
        await model.deleteAccount()

        #expect(model.accountAlert?.notice == .deleteNotSignedIn)
        #expect(model.account == .expired && model.deletionStage == .idle)
    }

    @Test func aDeletionWithNoAnswerIsFoundOutTheNextTimeTheAppStarts() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        // The service deletes the account, but its answer is lost, and then
        // it can't be reached.
        rig.coordinator.fail(.delete, with: .hangUp)
        rig.coordinator.keepFailing(.session, with: .hangUp)
        rig.coordinator.keepFailing(.hosts, with: .hangUp)
        await model.deleteAccount()
        #expect(model.deletionStage == .unconfirmed && model.accountAlert?.notice == .deleteUnconfirmed)
        #expect(model.account == .signedIn)
        model.movedToBackground()
        rig.coordinator.endSessions()
        rig.coordinator.stopFailing(.session)
        rig.coordinator.stopFailing(.hosts)

        // The next time it starts, the list ends because the session has,
        // and the app says that the account was deleted, not that the
        // session expired.
        let next = app(on: rig)
        #expect(next.account == .signedIn && next.deletionStage == .unconfirmed)
        try await until { next.account == .signedOut }
        #expect(next.accountAlert?.notice == .accountDeleted && next.deletionStage == .idle)
        #expect(app(on: rig).account == .signedOut)
    }

    @Test func aDeletionWithNoAnswerThatDidNotHappenSaysSoAndListsTheMacsAgain() async throws {
        let (rig, model) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.delete, with: .hangUp)
        rig.coordinator.keepFailing(.session, with: .hangUp)
        await model.deleteAccount()
        #expect(model.deletionStage == .unconfirmed)
        model.movedToBackground()
        rig.coordinator.stopFailing(.session)

        let next = app(on: rig)
        try await until { next.accountAlert?.notice == .accountStillThere }
        #expect(next.account == .signedIn && next.deletionStage == .idle)
        try await until { next.accountMacs == .loaded([studioMac]) }
    }
}
