import Foundation
@testable import Daylight

/// An app model on fake services, with sample Macs and waits that end at
/// once or never, so tests are deterministic.
@MainActor
struct Harness {
    /// The waits a test lets end at once. The others last until cancelled.
    struct Waits: OptionSet, Sendable {
        let rawValue: Int
        static let search = Waits(rawValue: 1 << 0)
        static let pin = Waits(rawValue: 1 << 1)
    }

    nonisolated static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    nonisolated static let pin = PIN([4, 8, 2, 1])
    /// The PIN after `pin`, so a test can tell a new PIN from the first.
    nonisolated static let nextPIN = PIN([0, 3, 5, 7])

    let discovery: FakeDiscoveryService
    let pairing: FakePairingService
    let account: FakeAccountService
    let connections: FakeConnectionService
    let preferences: FakePreferences
    let clipboard = FakeClipboard()
    let networkPaths: FakeNetworkPaths
    /// How long each wait was asked to last, in order.
    let sleeps = SleepLog()
    let model: AppModel

    init(device: DeviceKind = .iPhone,
         nearby: DiscoveryUpdate? = nil,
         macsAtAddresses: [String: NearbyMac] = [:],
         pairs: [PairedMac] = [],
         pairingOutcome: FakePairingService.Outcome = .accept,
         signedIn: Bool = false,
         unconfirmedDeletion: Bool = false,
         accountMacs: AccountMacsUpdate? = nil,
         account reopened: FakeAccountService? = nil,
         connectionOutcome: FakeConnectionService.Outcome = .connect,
         seenWelcome: Bool = true,
         pictureSettings: [MacID: PictureSettings] = [:],
         pointerMode: PointerMode = .trackpad,
         playsSound: Bool = true,
         networkPaths: FakeNetworkPaths = FakeNetworkPaths(),
         waits: Waits = []) {
        pairing = FakePairingService(pairs, outcome: pairingOutcome, pins: [Harness.pin, Harness.nextPIN],
                                     now: { Harness.now })
        discovery = FakeDiscoveryService(nearby, macsAtAddresses: macsAtAddresses, pairing: pairing)
        // The account stays as it was when the app is closed and reopened.
        account = reopened ?? FakeAccountService(signedIn: signedIn, unconfirmedDeletion: unconfirmedDeletion,
                                                 macs: accountMacs)
        self.networkPaths = networkPaths
        connections = FakeConnectionService(outcome: connectionOutcome)
        preferences = FakePreferences(hasSeenWelcome: seenWelcome)
        preferences.pictureSettings = pictureSettings
        preferences.pointerMode = pointerMode
        preferences.playsSound = playsSound
        // Each wait has its own length, so the sleep knows which one it is:
        // the search's 10 seconds, or a PIN's 90 and its backstop's 10.
        let sleeps = sleeps
        let timing = Timing(search: .seconds(10), pinBackstop: .seconds(10),
                            sleep: { duration in
                                await sleeps.record(duration)
                                let wait: Waits = duration == .seconds(10) ? .search : .pin
                                if waits.contains(wait) { return }
                                try await suspendUntilCancelled()
                            },
                            now: { Harness.now })
        model = AppModel(device: device, discovery: discovery, pairing: pairing, account: account,
                         connections: connections, preferences: preferences, clipboard: clipboard,
                         networkPaths: networkPaths, timing: timing)
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        model.trace = ConnectionTrace(observePath: false) { _ in }
        #endif
    }
}

/// The lengths of the waits a model asked for.
@MainActor
final class SleepLog {
    private(set) var durations: [Duration] = []

    func record(_ duration: Duration) {
        durations.append(duration)
    }
}

extension NearbyMac {
    /// The Mac as discovery reports it once it has proved it's a paired
    /// Mac.
    var proved: NearbyMac {
        var mac = self
        mac.isPaired = true
        return mac
    }
}

extension MacSummary {
    static let studio = MacSummary(id: SampleMacs.studioID, name: "Studio Mac", hostName: "studio.local")
    static let air = MacSummary(id: SampleMacs.airID, name: "MacBook Air", hostName: "macbook-air.local")
    /// MacBook Air as the account lists it, with no host name.
    static let airOnAccount = MacSummary(id: SampleMacs.airID, name: "MacBook Air")
}

extension MacCard {
    static func studio(_ status: Status) -> MacCard {
        MacCard(id: SampleMacs.studioID, name: "Studio Mac", status: status)
    }

    static func air(_ status: Status) -> MacCard {
        MacCard(id: SampleMacs.airID, name: "MacBook Air", status: status)
    }
}
