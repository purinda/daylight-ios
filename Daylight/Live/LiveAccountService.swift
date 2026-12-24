import DaylightAccount
import Foundation
import os

/// The account at Daylight's service, as this device uses it: Sign in with
/// Apple on Apple's sheet, the session that DaylightAccount keeps in this
/// device's Keychain, deleting the account, and the Macs on the account.
///
/// The Keychain is read once, as the app starts. If it refuses then, this
/// device reads as signed out until the app next starts, and nothing is
/// forgotten.
///
/// A session that the service no longer accepts stays in the Keychain, so
/// that the app still says that it has expired the next time it starts.
/// Signing in again takes its place, and signing out forgets it.
@MainActor
final class LiveAccountService: AccountService {
    private let account: DeviceAccount
    private let sheet: any AppleSheet
    private let now: @Sendable () -> Date
    private let pause: @Sendable (Duration) async throws -> Void
    /// The session this device keeps. It may have expired since, or ended
    /// at the service, which the Macs on the account then tell.
    private var session: AccountSession? {
        // The list of Macs is for the session it was asked with.
        didSet { if session != oldValue { stopWatchingMacs() } }
    }
    /// The Macs on the account, while the app watches them.
    private var macs: AccountMacsList?
    /// Whether a deletion was sent from this device and nobody knows yet
    /// what became of it, as far as this service has read or found out. The
    /// Keychain remembers it with the session.
    private(set) var hasUnconfirmedDeletion = false
    private static let log = Logger(subsystem: "org.nerdstorm.daylight.ios", category: "account")

    /// The account that `account` reaches, confirmed on `sheet`. Tests
    /// supply the time of day and the pause between two lists of Macs.
    init(account: DeviceAccount, sheet: any AppleSheet, now: @escaping @Sendable () -> Date = { Date() },
         pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.account = account
        self.sheet = sheet
        self.now = now
        self.pause = pause
        do {
            session = try account.session()
            if let session { hasUnconfirmedDeletion = try account.hasUnconfirmedDeletion(of: session) }
        } catch {
            Self.log.error("Can't read the account session: \(String(describing: error), privacy: .public)")
        }
    }

    /// Resolve this at tap time. A restored pairing can outlive its account.
    func connectionDirectory() -> DirectoryClient? {
        guard let session, !hasUnconfirmedDeletion else { return nil }
        guard !session.hasExpired(at: now()) else {
            macs?.expired()
            return nil
        }
        return DirectoryClient(session: session, onUnauthorized: { [weak self] in
            Task { @MainActor in
                guard let self, self.session == session else { return }
                self.macs?.expired()
            }
        })
    }

    var isSignedIn: Bool { session != nil }

    // MARK: Signing in and out

    func signIn() async throws {
        let apple = try await confirmWithApple()
        do {
            session = try await account.signIn(with: apple)
            hasUnconfirmedDeletion = false
        } catch is CancellationError {
            throw AccountError.cancelled
        } catch {
            Self.log.error("Can't sign in: \(String(describing: error), privacy: .public)")
            throw AccountError.failed
        }
    }

    /// Signing out can't fail for the person: this device forgets the
    /// session first, even offline. If the service doesn't confirm, the
    /// session ends there by itself when it expires, and nobody holds it.
    /// Only a Keychain that refuses leaves the session on this device, which
    /// then reads as signed in again the next time the app starts.
    func signOut() async {
        guard let session else { return }
        self.session = nil
        hasUnconfirmedDeletion = false
        do {
            try await account.signOut(session)
        } catch {
            Self.log.error("Signed out, but not all the way: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: Deleting the account

    func deleteAccount(confirmed: @escaping @MainActor () -> Void) async throws -> AccountDeletion {
        guard let session else { throw AccountError.notSignedIn }
        let apple = try await confirmWithApple()
        confirmed()
        hasUnconfirmedDeletion = true
        let ended: Result<DaylightAccount.AccountDeletion, any Error>
        do {
            ended = .success(try await account.deleteAccount(of: session, confirmedBy: apple))
        } catch {
            ended = .failure(error)
        }
        // Signing out forgot the deletion with the session, so whatever
        // became of it, it ends in silence.
        guard self.session == session else { throw AccountError.cancelled }
        switch ended {
        case .success(let found):
            return settle(found)
        case .failure(let error as DaylightAccount.AccountError):
            // Nothing was deleted, so nothing is left to confirm.
            Self.log.error("Can't delete the account: \(String(describing: error), privacy: .public)")
            hasUnconfirmedDeletion = false
            // DaylightAccount has forgotten a session that has ended.
            if error == .notSignedIn { self.session = nil }
            throw AccountError(refusing: error)
        case .failure:
            // The task was cancelled. Nothing was sent if nothing is
            // remembered. Otherwise the checks stopped before they found
            // out, and the account may be gone all the same.
            hasUnconfirmedDeletion = (try? account.hasUnconfirmedDeletion(of: session)) ?? true
            guard hasUnconfirmedDeletion else { throw AccountError.cancelled }
            return .unconfirmed
        }
    }

    func checkDeletion() async -> AccountDeletion? {
        guard let session, hasUnconfirmedDeletion else { return nil }
        let found: DaylightAccount.AccountDeletion?
        do {
            found = try await account.checkDeletion(of: session)
        } catch {
            // The Keychain can't be read, or the task was cancelled. Either
            // way nobody knows yet.
            Self.log.error("Can't check the deletion: \(String(describing: error), privacy: .public)")
            found = .unconfirmed
        }
        // Signing out forgot the deletion with the session, so there is
        // nothing to tell.
        guard self.session == session else { return nil }
        // DaylightAccount remembers no deletion, so none is unconfirmed.
        guard let found else {
            hasUnconfirmedDeletion = false
            return nil
        }
        return settle(found)
    }

    // MARK: The Macs on the account

    func watchMacs(_ update: @escaping @MainActor (AccountMacsUpdate) -> Void) {
        stopWatchingMacs()
        // Without a session there is nothing to ask with.
        guard let session else { return update(.expired) }
        let macs = AccountMacsList(session: session, now: now, pause: pause, update: update)
        self.macs = macs
        macs.ask()
    }

    func stopWatchingMacs() {
        macs?.stop()
        macs = nil
    }

    func retryMacs() {
        macs?.ask()
    }

    /// Remembers what a deletion or a check found about the session, and
    /// says it as the app does.
    private func settle(_ found: DaylightAccount.AccountDeletion) -> AccountDeletion {
        hasUnconfirmedDeletion = found == .unconfirmed
        // DaylightAccount has forgotten the session with its account.
        if found == .deleted { session = nil }
        return AccountDeletion(found)
    }

    /// Shows Apple's sheet with a new nonce from the service, and returns
    /// what the person confirmed on it, to send once.
    private func confirmWithApple() async throws(AccountError) -> AppleSignIn {
        do {
            let nonce = try await account.nonce()
            return try AppleSignIn(nonce: nonce, code: await sheet.code(nonce: nonce.value))
        } catch AppleSheetError.cancelled {
            throw .cancelled
        } catch is CancellationError {
            throw .cancelled
        } catch {
            Self.log.error("Can't confirm with Apple: \(String(describing: error), privacy: .public)")
            throw .failed
        }
    }
}

extension LiveAccountService {
    /// The Keychain service the app's session is kept under. Tests keep
    /// theirs under services of their own.
    static let appService = "org.nerdstorm.daylight.ios.account"

    /// The account at the service that `info`, the app's Info.plist, names:
    /// its session in this device's Keychain under `service`, confirmed on
    /// Apple's own sheet. Nil if the app was built without a service it
    /// accepts.
    convenience init?(builtInto info: [String: Any]?, keptUnder service: String = appService) {
        guard let origin = CoordinatorOrigin(builtInto: info) else { return nil }
        self.init(account: DeviceAccount(origin: origin, service: service), sheet: SystemAppleSheet())
    }
}

private extension AccountError {
    /// Why nothing was deleted, as the app tells it.
    init(refusing error: DaylightAccount.AccountError) {
        self = switch error {
        case .differentAppleAccount: .differentAppleAccount
        case .notSignedIn: .notSignedIn
        default: .failed
        }
    }
}

private extension AccountDeletion {
    /// What DaylightAccount found, as the app tells it.
    init(_ found: DaylightAccount.AccountDeletion) {
        self = switch found {
        case .deleted: .deleted
        case .stillThere: .stillThere
        case .unconfirmed: .unconfirmed
        case .sessionExpired: .sessionExpired
        }
    }
}
