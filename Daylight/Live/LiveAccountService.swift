import DaylightAccount
import Foundation
import os

/// The account at Daylight's service, as this device uses it: Sign in with
/// Apple on Apple's sheet, and the session that DaylightAccount keeps in
/// this device's Keychain.
///
/// The Keychain is read once, as the app starts. If it refuses then, this
/// device reads as signed out until the app next starts, and nothing is
/// forgotten.
@MainActor
final class LiveAccountService {
    private let account: DeviceAccount
    private let sheet: any AppleSheet
    /// The session this device keeps. It may have expired since, or ended
    /// at the service, which the Macs on the account then tell.
    private var session: AccountSession?
    private static let log = Logger(subsystem: "org.nerdstorm.daylight.ios", category: "account")

    /// The account that `account` reaches, confirmed on `sheet`.
    init(account: DeviceAccount, sheet: any AppleSheet) {
        self.account = account
        self.sheet = sheet
        do {
            session = try account.session()
        } catch {
            Self.log.error("Can't read the account session: \(String(describing: error), privacy: .public)")
        }
    }

    var isSignedIn: Bool { session != nil }

    // MARK: Signing in and out

    func signIn() async throws {
        let apple = try await confirmWithApple()
        do {
            session = try await account.signIn(with: apple)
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
        do {
            try await account.signOut(session)
        } catch {
            Self.log.error("Signed out, but not all the way: \(String(describing: error), privacy: .public)")
        }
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
