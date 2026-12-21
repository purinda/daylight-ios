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

    private(set) var pairedMacs: [PairedMac]
    let nameOnMacs: String
    var outcome: Outcome
    /// Whether this device can't make a PIN, as when it has no random
    /// bytes.
    var cannotMakePIN = false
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
        // The Mac withdraws a request after 90 seconds.
        return PairingRequest(mac: mac, pin: pin, expires: now().addingTimeInterval(90))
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
        let paired = PairedMac(id: mac.id, name: mac.name)
        pairedMacs.removeAll { $0.id == mac.id }
        pairedMacs.append(paired)
        return paired
    }

    func forget(_ mac: MacID) {
        forgotten.append(mac)
        pairedMacs.removeAll { $0.id == mac }
    }
}
