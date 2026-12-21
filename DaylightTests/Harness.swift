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
    let model: AppModel

    init(device: DeviceKind = .iPhone,
         nearby: DiscoveryUpdate? = nil,
         macsAtAddresses: [String: NearbyMac] = [:],
         pairs: [PairedMac] = [],
         pairingOutcome: FakePairingService.Outcome = .accept,
         signedIn: Bool = false,
         accountMacs: AccountMacsUpdate? = nil,
         connectionOutcome: FakeConnectionService.Outcome = .connect,
         seenWelcome: Bool = true,
         pictureSettings: [MacID: PictureSettings] = [:],
         pointerMode: PointerMode = .trackpad,
         playsSound: Bool = true,
         waits: Waits = []) {
        discovery = FakeDiscoveryService(nearby, macsAtAddresses: macsAtAddresses)
        pairing = FakePairingService(pairs, outcome: pairingOutcome)
        account = FakeAccountService(signedIn: signedIn, macs: accountMacs)
        connections = FakeConnectionService(outcome: connectionOutcome)
        preferences = FakePreferences(hasSeenWelcome: seenWelcome)
        preferences.pictureSettings = pictureSettings
        preferences.pointerMode = pointerMode
        preferences.playsSound = playsSound
        // Each wait has its own length, so the sleep knows which one it is.
        let timing = Timing(search: .seconds(10), pin: .seconds(90),
                            sleep: { duration in
                                let wait: Waits = duration == .seconds(10) ? .search : .pin
                                if waits.contains(wait) { return }
                                try await suspendUntilCancelled()
                            },
                            now: { Harness.now })
        // The first PIN, then the next one for every later request.
        let pins = PINs()
        model = AppModel(device: device, discovery: discovery, pairing: pairing, account: account,
                         connections: connections, preferences: preferences, timing: timing,
                         makePIN: { pins.next() })
    }
}

/// Hands out `Harness.pin`, then `Harness.nextPIN`.
@MainActor
private final class PINs {
    private var count = 0

    func next() -> PIN {
        count += 1
        return count == 1 ? Harness.pin : Harness.nextPIN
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
