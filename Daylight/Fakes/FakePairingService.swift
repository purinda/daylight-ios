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
        /// No answer, until cancelled.
        case wait
    }

    /// A request to pair, as the Mac would receive it.
    struct Request: Equatable {
        let mac: NearbyMac
        let pin: PIN
        let deviceName: String
    }

    private(set) var pairedMacs: [PairedMac]
    var outcome: Outcome
    private(set) var requests: [Request] = []
    private(set) var forgotten: [MacID] = []

    init(_ pairedMacs: [PairedMac] = [], outcome: Outcome = .accept) {
        self.pairedMacs = pairedMacs
        self.outcome = outcome
    }

    func pair(with mac: NearbyMac, pin: PIN, deviceName: String) async throws -> PairedMac {
        requests.append(Request(mac: mac, pin: pin, deviceName: deviceName))
        switch outcome {
        case .accept:
            break
        case .acceptAfter(let delay):
            try await Task.sleep(for: delay)
        case .fail(let failure):
            throw failure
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
