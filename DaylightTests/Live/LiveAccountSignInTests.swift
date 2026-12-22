import DaylightAccount
import Foundation
import Testing
@testable import Daylight
@testable import DaylightAccount

// The app's own, which DaylightAccount's have the names of.
private typealias AccountError = Daylight.AccountError

/// Signing in and out with the live account service, against a stand-in for
/// Daylight's account service on 127.0.0.1 and a stand-in for Apple's sheet.
/// The account is made up, and nothing reaches Apple or the internet.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LiveAccountSignInTests {
    // MARK: Signing in

    @Test func startsSignedOut() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        #expect(!rig.launch().isSignedIn)
        #expect(rig.coordinator.requests.isEmpty)
    }

    @Test func signsInWithApplesCodeAndKeepsTheSession() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        try await service.signIn()

        #expect(service.isSignedIn)
        // Apple's sheet got the service's nonce exactly as it was, and the
        // service got that nonce back with Apple's code.
        let nonce = try #require(rig.sheet.nonces.first)
        #expect(rig.sheet.nonces.count == 1 && nonce.count == 64)
        let exchange = try #require(rig.coordinator.requests(on: .exchange).first)
        #expect(try JSONDecoder().decode([String: String].self, from: exchange.body)
            == ["nonce": nonce, "code": "code-for-this-apple-account"])
        // The session is the one the service made, and it's still there the
        // next time the app starts.
        let session = try #require(try rig.vault.session())
        #expect(Array(rig.coordinator.sessions.keys) == [session.token.value])
        #expect(rig.launch().isSignedIn)
        // Neither request carried a session, and no address carries a token.
        #expect(rig.coordinator.requests.allSatisfy { $0.token == nil && !$0.target.contains(session.token.value) })
    }

    @Test func closingApplesSheetSignsNobodyIn() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.sheet.outcome = .failure(.cancelled)
        let service = rig.launch()
        await #expect(throws: AccountError.cancelled) { try await service.signIn() }

        #expect(!service.isSignedIn && !rig.launch().isSignedIn)
        #expect(rig.coordinator.requests(on: .exchange).isEmpty)
    }

    @Test func aSignInThatIsCancelledSaysNothing() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        rig.coordinator.gate(.exchange).holds = true
        let signingIn = Task { try await service.signIn() }
        await rig.coordinator.gate(.exchange).untilSomeoneWaits()
        signingIn.cancel()
        rig.coordinator.gate(.exchange).letGo()

        // As when the person closes the sheet: no alert, and nobody signed in.
        await #expect(throws: AccountError.cancelled) { try await signingIn.value }
        #expect(!service.isSignedIn && !rig.launch().isSignedIn)
    }

    @Test(arguments: [LoopbackCoordinator.Fault.status(500), .status(429), .hangUp])
    func neverOpensApplesSheetIfTheServiceGivesNoNonce(_ fault: LoopbackCoordinator.Fault) async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.coordinator.fail(.nonce, with: fault)
        let service = rig.launch()
        await #expect(throws: AccountError.failed) { try await service.signIn() }

        #expect(rig.sheet.nonces.isEmpty && !service.isSignedIn)
    }

    @Test func failsIfNothingAnswersAtTheService() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.coordinator.stop()
        let service = rig.launch()
        await #expect(throws: AccountError.failed) { try await service.signIn() }
        #expect(rig.sheet.nonces.isEmpty && !service.isSignedIn)
    }

    @Test func failsIfApplesSheetFails() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.sheet.outcome = .failure(.failed)
        let service = rig.launch()
        await #expect(throws: AccountError.failed) { try await service.signIn() }

        #expect(!service.isSignedIn)
        #expect(rig.coordinator.requests(on: .exchange).isEmpty)
    }

    @Test func failsIfTheServiceRefusesApplesCode() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.sheet.outcome = .success(Data("a-code-apple-never-gave".utf8))
        let service = rig.launch()
        await #expect(throws: AccountError.failed) { try await service.signIn() }

        #expect(rig.coordinator.requests(on: .exchange).count == 1)
        #expect(!service.isSignedIn && !rig.launch().isSignedIn)
    }

    @Test func neverSendsWhatCantBeApplesCode() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.sheet.outcome = .success(Data())
        let service = rig.launch()
        await #expect(throws: AccountError.failed) { try await service.signIn() }

        #expect(rig.coordinator.requests(on: .exchange).isEmpty && !service.isSignedIn)
    }

    @Test func showsApplesSheetWithANewNonceEachTime() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        rig.sheet.outcome = .failure(.cancelled)
        await #expect(throws: AccountError.cancelled) { try await service.signIn() }
        rig.sheet.outcome = .success(LoopbackCoordinator.ownCode)
        try await service.signIn()

        #expect(rig.sheet.nonces.count == 2 && Set(rig.sheet.nonces).count == 2)
        #expect(rig.coordinator.requests(on: .nonce).count == 2)
    }

    @Test func aCancelledSignInIsSilent() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        rig.coordinator.gate(.nonce).holds = true
        let service = rig.launch()
        let signIn = Task { try await service.signIn() }
        await rig.coordinator.gate(.nonce).untilSomeoneWaits()
        signIn.cancel()
        rig.coordinator.gate(.nonce).letGo()

        await #expect(throws: AccountError.cancelled) { try await signIn.value }
        #expect(rig.sheet.nonces.isEmpty && !service.isSignedIn)
    }

    @Test func signingInAgainTakesThePlaceOfASessionThatExpired() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let expired = try rig.keep(expiring: Date(timeIntervalSinceNow: -60))
        let service = rig.launch()
        // The session is kept after it expires, so that the app can say so.
        #expect(service.isSignedIn)
        try await service.signIn()

        let session = try #require(try rig.vault.session())
        #expect(session != expired && rig.coordinator.sessions[session.token.value] != nil)
        #expect(service.isSignedIn)
    }

    // MARK: The Keychain

    @Test func readsAsSignedOutWhileTheKeychainRefusesAndForgetsNothing() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        try await rig.launch().signIn()
        rig.keychain.refuses = true
        let service = rig.launch()
        #expect(!service.isSignedIn)

        // The session is still there the next time the app starts.
        rig.keychain.refuses = false
        #expect(rig.launch().isSignedIn)
        #expect(rig.coordinator.sessions.count == 1)
    }

    @Test func failsToSignInIfTheKeychainWontKeepTheSession() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        rig.keychain.refuses = true
        await #expect(throws: AccountError.failed) { try await service.signIn() }

        #expect(!service.isSignedIn)
        rig.keychain.refuses = false
        #expect(!rig.launch().isSignedIn)
    }

    // MARK: Signing out

    @Test func signsOutHereAndAtTheService() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        try await service.signIn()
        let token = try #require(try rig.vault.session()).token.value
        await service.signOut()

        #expect(!service.isSignedIn && !rig.launch().isSignedIn)
        #expect(rig.coordinator.requests(on: .signOut).map(\.token) == [token])
        #expect(rig.coordinator.sessions.isEmpty)
    }

    @Test func signsOutHereEvenIfTheServiceNeverHears() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        try await service.signIn()
        rig.coordinator.keepFailing(.signOut, with: .hangUp)
        await service.signOut()

        // This device has forgotten the session. The service still accepts
        // it until it expires, but nobody holds it.
        #expect(!service.isSignedIn && !rig.launch().isSignedIn)
        #expect(try rig.vault.session() == nil)
        #expect(rig.coordinator.sessions.count == 1)
    }

    @Test func aKeychainThatRefusesKeepsTheSessionThatWasSignedOut() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        let service = rig.launch()
        try await service.signIn()
        rig.keychain.refuses = true
        await service.signOut()

        // It reads as signed out until the app next starts, and the service
        // has ended the session.
        #expect(!service.isSignedIn)
        #expect(rig.coordinator.sessions.isEmpty)
        // The Keychain still has it, so the next start reads as signed in
        // with a session that has ended.
        rig.keychain.refuses = false
        #expect(rig.launch().isSignedIn)
    }

    @Test func signingOutWhenSignedOutAsksNothing() async throws {
        let rig = try await AccountRig.start()
        defer { rig.remove() }
        await rig.launch().signOut()
        #expect(rig.coordinator.requests.isEmpty)
    }
}
