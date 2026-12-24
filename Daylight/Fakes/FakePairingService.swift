import Foundation

/// Pairing that answers as it is told, for previews and tests. It never
/// contacts a Mac.
@MainActor
final class FakePairingService: PairingService {
    /// How a request to pair ends.
    enum Outcome {
        /// The Mac's owner accepts at once.
        case accept
        /// The Mac's owner accepts after a while, for interactive previews.
        case acceptAfter(Duration)
        case fail(PairingFailure)
        /// iOS denied Local Network access.
        case localNetworkDenied
        /// No answer, until cancelled.
        case wait
    }

    /// Why a pairing wasn't removed.
    struct Refused: Error {}

    private(set) var pairedMacs: [PairedMac]
    let nameOnMacs: String
    var outcome: Outcome
    /// Whether this device can't make a PIN, as when it has no random
    /// bytes.
    var cannotMakePIN = false
    /// Whether this device can't remove a pairing, as when the Keychain
    /// refuses.
    var cannotForget = false
    /// Paired Macs that removed this device, so they can't prove the
    /// pairing. Pairing with one again replaces the pairing, and it proves
    /// it again.
    var removedThisDevice: Set<MacID> = []
    /// Told once a pairing is removed, as the real service tells discovery.
    var pairingRemoved: (@MainActor () -> Void)?
    /// The requests sent to Macs, as the Macs received them.
    private(set) var requests: [PairingRequest] = []
    private(set) var forgotten: [MacID] = []
    /// The PINs requests show, in turn. The last one repeats.
    private let pins: [PIN]
    private var pinsUsed = 0
    private let now: @Sendable () -> Date

    init(_ pairedMacs: [PairedMac] = [], outcome: Outcome = .accept, nameOnMacs: String = SampleMacs.nameOnMacs,
         pins: [PIN] = [SampleMacs.pin], now: @escaping @Sendable () -> Date = { Date() }) {
        precondition(!pins.isEmpty, "A fake needs a PIN to show")
        self.pairedMacs = pairedMacs
        self.outcome = outcome
        self.nameOnMacs = nameOnMacs
        self.pins = pins
        self.now = now
    }

    func begin(with mac: NearbyMac) throws -> PairingRequest {
        if cannotMakePIN { throw PairingFailure.failed }
        let pin = pins[min(pinsUsed, pins.count - 1)]
        pinsUsed += 1
        // A Mac withdraws a request after 90 seconds, and Sunshine after 5
        // minutes.
        return PairingRequest(mac: mac, pin: pin, expires: now().addingTimeInterval(mac.kind == .mac ? 90 : 300))
    }

    func pair(_ request: PairingRequest) async throws -> PairedMac {
        let mac = request.mac
        requests.append(request)
        switch outcome {
        case .accept:
            break
        case .acceptAfter(let delay):
            try await Task.sleep(for: delay)
        case .fail(let failure):
            throw failure
        case .localNetworkDenied:
            throw LocalNetworkDenied()
        case .wait:
            try await suspendUntilCancelled()
        }
        let paired = PairedMac(id: mac.id, name: mac.name, kind: mac.kind)
        save(paired)
        removedThisDevice.remove(mac.id)
        return paired
    }

    /// Whether a Mac proves it's a paired Mac, as DaylightPairing's check
    /// over a connection pinned to the Mac's certificate does.
    func proves(_ mac: MacID) -> Bool {
        pairedMacs.contains { $0.id == mac } && !removedThisDevice.contains(mac)
    }

    /// Saves a pairing in place of the stored one, as a check that found
    /// the Mac does with the Mac's name as it is now.
    func save(_ mac: PairedMac) {
        pairedMacs.removeAll { $0.id == mac.id }
        pairedMacs.append(mac)
    }

    func forget(_ mac: MacID) throws {
        forgotten.append(mac)
        if cannotForget { throw Refused() }
        pairedMacs.removeAll { $0.id == mac }
        pairingRemoved?()
    }
}
