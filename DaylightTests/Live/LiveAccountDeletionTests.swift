import DaylightAccount
import Foundation
import Testing
@testable import Daylight
@testable import DaylightAccount

// The app's own, which DaylightAccount's have the names of.
private typealias AccountError = Daylight.AccountError
private typealias AccountDeletion = Daylight.AccountDeletion

/// Deleting the account with the live account service, and finding out
/// later what became of a deletion that got no answer, against a stand-in
/// for Daylight's account service on 127.0.0.1. The account is made up, and
/// nothing reaches Apple or the internet. No time passes between the checks
/// of a deletion, which really take up to 75 seconds.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LiveAccountDeletionTests {
    /// Counts how often the person confirmed on Apple's sheet.
    private final class Confirmations {
        var count = 0
    }

    private let confirmations = Confirmations()

    /// A device that has signed in.
    private func signedIn() async throws -> (rig: AccountRig, service: LiveAccountService) {
        let rig = try await AccountRig.start()
        let service = rig.launch()
        try await service.signIn()
        return (rig, service)
    }

    private func delete(with service: LiveAccountService) async throws -> AccountDeletion {
        try await service.deleteAccount { [confirmations] in confirmations.count += 1 }
    }

    /// A device whose deletion got no answer, and couldn't be checked.
    private func unconfirmed() async throws -> (rig: AccountRig, service: LiveAccountService) {
        let (rig, service) = try await signedIn()
        rig.coordinator.fail(.delete, with: .hangUp)
        rig.coordinator.keepFailing(.session, with: .hangUp)
        #expect(try await delete(with: service) == .unconfirmed)
        return (rig, service)
    }

    // MARK: Deleting

    @Test func deletesTheAccountOnceThePersonConfirmsOnApplesSheet() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        let session = try #require(try rig.vault.session())
        rig.coordinator.gate(.delete).holds = true
        let deleting = Task { try await delete(with: service) }
        await rig.coordinator.gate(.delete).untilSomeoneWaits()

        // The person has confirmed, and the deletion is remembered as
        // unconfirmed from before it's sent.
        #expect(confirmations.count == 1 && service.hasUnconfirmedDeletion)
        #expect(service.connectionDirectory() == nil)
        #expect(try rig.vault.unconfirmedDeletion(of: session) != nil)
        #expect(rig.launch().hasUnconfirmedDeletion)
        rig.coordinator.gate(.delete).letGo()
        #expect(try await deleting.value == .deleted)

        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(!rig.launch().isSignedIn)
        #expect(rig.coordinator.sessions.isEmpty)
        // Apple's sheet had a nonce of its own, which went back with its
        // code and this device's session.
        #expect(rig.sheet.nonces.count == 2 && Set(rig.sheet.nonces).count == 2)
        let sent = try #require(rig.coordinator.requests(on: .delete).first)
        #expect(sent.token == session.token.value)
        #expect(try JSONDecoder().decode([String: String].self, from: sent.body)
            == ["nonce": rig.sheet.nonces[1], "code": "code-for-this-apple-account"])
        #expect(rig.coordinator.requests(on: .delete).count == 1)
    }

    @Test func closingApplesSheetDeletesNothing() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.sheet.outcome = .failure(.cancelled)
        await #expect(throws: AccountError.cancelled) { try await delete(with: service) }

        #expect(confirmations.count == 0)
        #expect(rig.coordinator.requests(on: .delete).isEmpty)
        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
    }

    @Test func failsBeforeAnyoneConfirmsIfApplesSheetCantOpen() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.nonce, with: .status(500))
        await #expect(throws: AccountError.failed) { try await delete(with: service) }
        rig.sheet.outcome = .failure(.failed)
        await #expect(throws: AccountError.failed) { try await delete(with: service) }
        rig.sheet.outcome = .success(Data())
        await #expect(throws: AccountError.failed) { try await delete(with: service) }

        #expect(confirmations.count == 0)
        #expect(rig.coordinator.requests(on: .delete).isEmpty)
        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
    }

    @Test func confirmingWithAnotherAppleAccountDeletesNothing() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.sheet.outcome = .success(LoopbackCoordinator.otherCode)
        await #expect(throws: AccountError.differentAppleAccount) { try await delete(with: service) }

        #expect(confirmations.count == 1)
        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
        #expect(rig.coordinator.sessions.count == 1)
        #expect(rig.coordinator.requests(on: .session).isEmpty)
    }

    @Test func forgetsASessionThatTheServiceNoLongerAccepts() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        // As when the account was deleted on another device.
        rig.coordinator.endSessions()
        await #expect(throws: AccountError.notSignedIn) { try await delete(with: service) }

        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(!rig.launch().isSignedIn)
        #expect(rig.coordinator.requests(on: .session).isEmpty)
    }

    @Test(arguments: [LoopbackCoordinator.Fault.status(400), .status(503, headers: ["Daylight-Account": "kept"])])
    func aRefusalFromTheServiceIsFinal(_ refusal: LoopbackCoordinator.Fault) async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.delete, with: refusal)
        await #expect(throws: AccountError.failed) { try await delete(with: service) }

        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
        // Nothing is checked, because nothing is left to find out.
        #expect(rig.coordinator.requests(on: .session).isEmpty)
    }

    @Test func sendsNothingIfTheKeychainCantRememberTheDeletion() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.keychain.refuses = true
        await #expect(throws: AccountError.failed) { try await delete(with: service) }

        #expect(rig.coordinator.requests(on: .delete).isEmpty)
        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
    }

    @Test func doesNothingWhenSignedOut() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        await #expect(throws: AccountError.notSignedIn) { try await delete(with: service) }
        #expect(await service.checkDeletion() == nil)
        #expect(rig.coordinator.requests.isEmpty && rig.sheet.nonces.isEmpty && confirmations.count == 0)
    }

    // MARK: A deletion that got no answer

    @Test(arguments: [LoopbackCoordinator.Fault.hangUp, .status(502), .status(503), .status(504)])
    func checksAfterALostAnswerAndFindsTheAccountGone(_ lost: LoopbackCoordinator.Fault) async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        // The service deleted the account, and its answer never arrived.
        rig.coordinator.fail(.delete, with: lost)
        rig.coordinator.endSessions()
        #expect(try await delete(with: service) == .deleted)

        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(!rig.launch().isSignedIn)
        #expect(rig.coordinator.requests(on: .delete).count == 1)
    }

    @Test func checksAfterALostAnswerAndFindsTheAccountStillThere() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.delete, with: .hangUp)
        #expect(try await delete(with: service) == .stillThere)

        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
        // It kept checking for as long as a deletion can take.
        #expect(rig.coordinator.requests(on: .session).count > 10)
        #expect(rig.coordinator.requests(on: .delete).count == 1)
    }

    @Test func staysUnconfirmedWhileTheServiceCantBeReached() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }

        #expect(service.isSignedIn && service.hasUnconfirmedDeletion)
        // The app finds it the next time it starts.
        #expect(rig.launch().isSignedIn && rig.launch().hasUnconfirmedDeletion)
    }

    @Test func signingOutDuringTheChecksEndsTheDeletionInSilence() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.delete, with: .hangUp)
        rig.coordinator.gate(.session).holds = true
        let deleting = Task { try await delete(with: service) }
        await rig.coordinator.gate(.session).untilSomeoneWaits()
        await service.signOut()
        rig.coordinator.gate(.session).holds = false
        rig.coordinator.gate(.session).letGo()

        await #expect(throws: AccountError.cancelled) { try await deleting.value }
        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(!rig.launch().isSignedIn)
    }

    /// Whether Sign Out reached the service while the deletion was on its
    /// way there.
    @Test(arguments: [true, false])
    func signingOutWhileTheDeletionIsSentEndsItInSilence(_ serviceHears: Bool) async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        if !serviceHears { rig.coordinator.keepFailing(.signOut, with: .hangUp) }
        rig.coordinator.gate(.delete).holds = true
        let deleting = Task { try await delete(with: service) }
        await rig.coordinator.gate(.delete).untilSomeoneWaits()
        await service.signOut()
        rig.coordinator.gate(.delete).holds = false
        rig.coordinator.gate(.delete).letGo()

        // The service refuses a session that signed out, and deletes the
        // account of one it still accepts. Either way the person has left,
        // and is told nothing.
        await #expect(throws: AccountError.cancelled) { try await deleting.value }
        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(!rig.launch().isSignedIn)
        #expect(rig.coordinator.requests(on: .session).isEmpty)
    }

    @Test func aDeletionCancelledBeforeItIsSentDeletesNothing() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.sheet.open.holds = true
        let deleting = Task { try await delete(with: service) }
        await rig.sheet.open.untilSomeoneWaits()
        deleting.cancel()
        rig.sheet.open.letGo()

        await #expect(throws: AccountError.cancelled) { try await deleting.value }
        #expect(rig.coordinator.requests(on: .delete).isEmpty)
        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(!rig.launch().hasUnconfirmedDeletion)
    }

    /// Whether the Keychain refuses when the checks are cancelled, so that
    /// nobody can read what it remembers of the deletion.
    @Test(arguments: [false, true])
    func aDeletionWhoseChecksWereCancelledIsUnconfirmed(_ keychainRefuses: Bool) async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        rig.coordinator.fail(.delete, with: .hangUp)
        rig.coordinator.gate(.session).holds = true
        let deleting = Task { try await delete(with: service) }
        await rig.coordinator.gate(.session).untilSomeoneWaits()
        rig.keychain.refuses = keychainRefuses
        deleting.cancel()
        rig.coordinator.gate(.session).letGo()

        // It was sent, so the account may be gone, and a later check tells.
        #expect(try await deleting.value == .unconfirmed)
        #expect(service.isSignedIn && service.hasUnconfirmedDeletion)
        rig.keychain.refuses = false
        #expect(rig.launch().hasUnconfirmedDeletion)
    }

    // MARK: Finding out later

    @Test func checksNothingUnlessADeletionIsUnconfirmed() async throws {
        let (rig, service) = try await signedIn()
        defer { rig.remove() }
        #expect(await service.checkDeletion() == nil)
        #expect(rig.coordinator.requests(on: .session).isEmpty)
        // Not even the Keychain is asked, which would have refused.
        rig.keychain.refuses = true
        #expect(await service.checkDeletion() == nil)
    }

    @Test func aDeletionThatIsNoLongerRememberedIsNoLongerUnconfirmed() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        let asked = rig.coordinator.requests(on: .session).count
        // As when something else has found out what became of it since.
        _ = try rig.vault.noteDeletion(of: try #require(try rig.vault.session()), sentAt: nil)
        #expect(await service.checkDeletion() == nil)

        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(rig.coordinator.requests(on: .session).count == asked)
    }

    @Test func aLaterCheckFindsTheAccountGone() async throws {
        let (rig, _) = try await unconfirmed()
        defer { rig.remove() }
        rig.coordinator.stopFailing(.session)
        rig.coordinator.endSessions()
        // As the app does the next time it starts.
        let later = rig.launch()
        #expect(await later.checkDeletion() == .deleted)

        #expect(!later.isSignedIn && !later.hasUnconfirmedDeletion)
        #expect(!rig.launch().isSignedIn)
        #expect(await later.checkDeletion() == nil)
    }

    @Test func aLaterCheckFindsTheAccountStillThere() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        rig.coordinator.stopFailing(.session)
        #expect(await service.checkDeletion() == .stillThere)

        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
        #expect(await service.checkDeletion() == nil)
    }

    @Test func aLaterCheckThatCantReachTheServiceLeavesItUnconfirmed() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        #expect(await service.checkDeletion() == .unconfirmed)
        #expect(service.isSignedIn && service.hasUnconfirmedDeletion)
        #expect(rig.launch().hasUnconfirmedDeletion)
    }

    @Test func aSessionThatExpiredMeanwhileCantTell() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        // Refused within a minute of its own end, so it may just have expired.
        let session = try rig.keep(expiring: Date(timeIntervalSinceNow: 30))
        try rig.vault.noteDeletion(of: session, sentAt: Date(timeIntervalSinceNow: -100))
        let service = rig.launch()
        #expect(service.isSignedIn && service.hasUnconfirmedDeletion)
        #expect(await service.checkDeletion() == .sessionExpired)

        // The expired session stays, so that the app can say so.
        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
    }

    @Test func aCheckIsUnconfirmedWhileTheKeychainRefuses() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        rig.coordinator.stopFailing(.session)
        rig.keychain.refuses = true
        #expect(await service.checkDeletion() == .unconfirmed)
        #expect(service.isSignedIn && service.hasUnconfirmedDeletion)

        // A launch meanwhile reads as signed out, and forgets nothing.
        #expect(!rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
        rig.keychain.refuses = false
        #expect(rig.launch().isSignedIn && rig.launch().hasUnconfirmedDeletion)
    }

    /// Whether the Keychain refuses once the person has signed out, so
    /// that the check can't read what is left of the deletion.
    @Test(arguments: [false, true])
    func signingOutDuringACheckEndsItWithNothingToTell(_ keychainRefuses: Bool) async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        rig.coordinator.stopFailing(.session)
        rig.coordinator.gate(.session).holds = true
        let check = Task { await service.checkDeletion() }
        await rig.coordinator.gate(.session).untilSomeoneWaits()
        await service.signOut()
        rig.keychain.refuses = keychainRefuses
        rig.coordinator.gate(.session).holds = false
        rig.coordinator.gate(.session).letGo()

        #expect(await check.value == nil)
        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
    }

    @Test func aCheckThatEndsAfterSigningOutTellsNothingWhateverItFound() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        rig.coordinator.stopFailing(.session)
        rig.coordinator.gate(.session).holds = true
        let check = Task { await service.checkDeletion() }
        await rig.coordinator.gate(.session).untilSomeoneWaits()
        // The Keychain refuses to forget the session, so the check goes on,
        // and finds a session that the service has ended well before its
        // time, as it would be if the account had been deleted.
        rig.keychain.refuses = true
        await service.signOut()
        rig.keychain.refuses = false
        rig.coordinator.gate(.session).holds = false
        rig.coordinator.gate(.session).letGo()

        // The person signed out, so nothing says that the account is gone.
        #expect(await check.value == nil)
        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
    }

    @Test func aCancelledCheckLeavesTheDeletionUnconfirmed() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        rig.coordinator.stopFailing(.session)
        rig.coordinator.gate(.session).holds = true
        let check = Task { await service.checkDeletion() }
        await rig.coordinator.gate(.session).untilSomeoneWaits()
        check.cancel()
        rig.coordinator.gate(.session).letGo()

        #expect(await check.value == .unconfirmed)
        #expect(service.isSignedIn && service.hasUnconfirmedDeletion)
    }

    @Test func signingOutForgetsAnUnconfirmedDeletion() async throws {
        let (rig, service) = try await unconfirmed()
        defer { rig.remove() }
        await service.signOut()

        #expect(!service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(await service.checkDeletion() == nil)
        #expect(!rig.launch().isSignedIn && !rig.launch().hasUnconfirmedDeletion)
    }

    @Test func signingInAgainForgetsAnUnconfirmedDeletion() async throws {
        let (rig, _) = try await unconfirmed()
        defer { rig.remove() }
        let service = rig.launch()
        try await service.signIn()

        #expect(service.isSignedIn && !service.hasUnconfirmedDeletion)
        #expect(!rig.launch().hasUnconfirmedDeletion)
    }
}
