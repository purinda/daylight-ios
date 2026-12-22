import DaylightAccount
import Foundation
import Security
import os
@testable import Daylight
@testable import DaylightAccount

/// Answers for the person on Apple's sheet, without Apple.
@MainActor
final class StandInAppleSheet: AppleSheet {
    /// What the sheet ends with: Apple's code once the person confirms, or
    /// why there is none.
    var outcome: Result<Data, AppleSheetError> = .success(LoopbackCoordinator.ownCode)
    /// Where the sheet stays open, while the gate holds.
    let open = Gate()
    /// The nonce each showing of the sheet was given.
    private(set) var nonces: [String] = []

    func code(nonce: String) async throws(AppleSheetError) -> Data {
        nonces.append(nonce)
        await open.pass()
        return try outcome.get()
    }
}

/// Time that passes only when something waits for it, so that the minute a
/// deletion's checks may take is no time at all. The time of day is this
/// device's, moved on as far as a test says.
final class SkippingClock: Sendable {
    private let passed = OSAllocatedUnfairLock(initialState: Duration.zero)
    private let ahead = OSAllocatedUnfairLock(initialState: TimeInterval.zero)

    /// The time of day.
    var now: Date { Date(timeIntervalSinceNow: ahead.withLock { $0 }) }

    /// Moves the time of day on, as if this long had gone by.
    func moveOn(by interval: TimeInterval) {
        ahead.withLock { $0 += interval }
    }

    var device: DeviceClock {
        DeviceClock(now: { [self] in now }, steady: { [passed] in passed.withLock { $0 } }, pause: { [passed] wait in
            passed.withLock { $0 += wait }
            try Task.checkCancellation()
        })
    }
}

/// The simulator's Keychain, which refuses every call while a test says so.
final class RefusableKeychain: Sendable {
    private let refusing = OSAllocatedUnfairLock(initialState: false)

    var refuses: Bool {
        get { refusing.withLock { $0 } }
        set { refusing.withLock { $0 = newValue } }
    }

    var calls: KeychainCalls {
        let system = KeychainCalls.system
        let refused = errSecInteractionNotAllowed
        return KeychainCalls(
            copy: { [self] in refuses ? (refused, nil) : system.copy($0) },
            add: { [self] in refuses ? refused : system.add($0) },
            update: { [self] in refuses ? refused : system.update($0, $1) },
            delete: { [self] in refuses ? refused : system.delete($0) })
    }
}

/// The pauses between two lists of the account's Macs, which end when a
/// test says. A pause ends by itself when its list stops, as a real one
/// does.
@MainActor
final class ListPauses {
    /// How long each pause was asked to be.
    private(set) var asked: [Duration] = []
    private var pause: Promise<Void>?
    private var arrival: Promise<Void>?

    func pause(_ duration: Duration) async throws {
        asked.append(duration)
        let pause = Promise<Void>()
        self.pause = pause
        defer { if self.pause === pause { self.pause = nil } }
        arrival?.fulfil(())
        arrival = nil
        try await pause.value
    }

    /// Returns once a list waits for its next turn.
    func untilAListWaits() async throws {
        guard pause == nil else { return }
        let arrival = Promise<Void>()
        self.arrival = arrival
        try await arrival.value
    }

    /// Ends the pause, as when the ten seconds are over.
    func end() {
        pause?.fulfil(())
        pause = nil
    }
}

/// What the account service reported, in order, for a test to wait for.
@MainActor
final class Reports<Value: Sendable> {
    /// How many were reported so far.
    private(set) var count = 0
    private var unread: [Value] = []
    private var reader: Promise<Value>?

    func report(_ value: Value) {
        count += 1
        if let reader {
            self.reader = nil
            reader.fulfil(value)
        } else {
            unread.append(value)
        }
    }

    /// The next one reported that no test has read yet. It throws once the
    /// test's time is up, so one that never comes fails the test.
    func next() async throws -> Value {
        if !unread.isEmpty { return unread.removeFirst() }
        let reader = Promise<Value>()
        self.reader = reader
        return try await reader.value
    }
}

/// A device with the live account service, a stand-in for Daylight's
/// account service on 127.0.0.1 and a stand-in for Apple's sheet. The
/// session is kept in the simulator's Keychain under a service of the
/// test's own, never the app's, and `remove()` takes it out again.
@MainActor
final class AccountRig {
    let coordinator: LoopbackCoordinator
    let sheet = StandInAppleSheet()
    let keychain = RefusableKeychain()
    let pauses = ListPauses()
    let clock = SkippingClock()
    private let service = "org.nerdstorm.daylight.ios.tests.\(UUID().uuidString)"

    static func start() async throws -> AccountRig {
        AccountRig(coordinator: try await LoopbackCoordinator.start())
    }

    private init(coordinator: LoopbackCoordinator) {
        self.coordinator = coordinator
    }

    /// What this device keeps of its session.
    var vault: SessionVault {
        SessionVault(origin: coordinator.origin, service: service, calls: keychain.calls)
    }

    /// The account service as each launch of the app makes it, except that
    /// no time passes between its requests, and the pause between two lists
    /// of Macs ends when the test says.
    func launch() -> LiveAccountService {
        let origin = coordinator.origin
        let client = AccountSessionClient(origin: origin, protocols: [], retries: Retries(pause: { _ in }))
        let account = DeviceAccount(origin: origin, client: client, vault: vault, clock: clock.device)
        return LiveAccountService(account: account, sheet: sheet, now: { [clock] in clock.now },
                                  pause: { [pauses] in try await pauses.pause($0) })
    }

    /// Keeps `session` here as if this device had signed in with it, though
    /// the service knows nothing of it.
    func keep(expiring expiresAt: Date) throws -> AccountSession {
        let token = try SessionToken(String(repeating: "e", count: 64))
        let session = AccountSession(origin: coordinator.origin, token: token, expiresAt: expiresAt)
        _ = try vault.replace(with: session)
        return session
    }

    /// Stops the service and removes what the test kept in the Keychain.
    func remove() {
        coordinator.stop()
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                      kSecAttrSynchronizable: kSecAttrSynchronizableAny]
        SecItemDelete(query as CFDictionary)
    }
}
