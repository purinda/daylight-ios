import DaylightAccount
import Foundation

/// The Macs on the account that are hosting, asked for again every ten
/// seconds as on the Mac, for as long as the service accepts the session.
/// It reports the first answer and then each change.
@MainActor
final class AccountMacsList {
    /// Between one answer and asking again.
    static let interval: Duration = .seconds(10)

    private let session: AccountSession
    private let directory: DirectoryClient
    private let now: @Sendable () -> Date
    private let pause: @Sendable (Duration) async throws -> Void
    private let update: @MainActor (AccountMacsUpdate) -> Void
    private var asking: Task<Void, Never>?
    /// What was reported last, since asking began.
    private var reported: AccountMacsUpdate?

    /// The Macs on the account that `session` is signed in to.
    init(session: AccountSession, now: @escaping @Sendable () -> Date,
         pause: @escaping @Sendable (Duration) async throws -> Void,
         update: @escaping @MainActor (AccountMacsUpdate) -> Void) {
        self.session = session
        directory = DirectoryClient(session: session)
        self.now = now
        self.pause = pause
        self.update = update
    }

    deinit {
        asking?.cancel()
    }

    /// Asks the service now, and reports its answer even if nothing has
    /// changed. From then on it asks every ten seconds, until `stop()` or
    /// the session has ended.
    func ask() {
        asking?.cancel()
        reported = nil
        asking = Task { [weak self, session, directory, now, pause] in
            while !Task.isCancelled {
                let found = await Self.macs(from: directory, for: session, at: now())
                // An answer that comes after `stop()`, or after asking again,
                // changes nothing.
                guard !Task.isCancelled, self?.report(found) == true else { return }
                do { try await pause(AccountMacsList.interval) } catch { return }
            }
        }
    }

    /// Stops asking. Nothing more is reported.
    func stop() {
        asking?.cancel()
        asking = nil
    }

    /// A request to open a desktop also detects a revoked session.
    func expired() {
        stop()
        _ = report(.expired)
    }

    /// Reports `found` if it's news. False once the session has ended, and
    /// with it the asking.
    private func report(_ found: AccountMacsUpdate) -> Bool {
        if found != reported {
            reported = found
            update(found)
        }
        return found != .expired
    }

    /// One answer from the service. The service lists only the Macs that are
    /// hosting now, so each is online.
    private nonisolated static func macs(from directory: DirectoryClient, for session: AccountSession,
                                         at date: Date) async -> AccountMacsUpdate {
        // The service refuses a session past its own end, so it isn't sent.
        guard !session.hasExpired(at: date) else { return .expired }
        do {
            return .macs(try await directory.hosts().map {
                AccountMac(id: MacID(host: $0.id), name: $0.name, isOnline: true)
            })
        } catch DaylightAccount.AccountError.httpStatus(401) {
            return .expired
        } catch {
            return .unavailable
        }
    }
}
