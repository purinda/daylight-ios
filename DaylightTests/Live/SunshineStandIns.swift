import DaylightPairing
import Foundation
@testable import Daylight
@testable import GameStream

/// A computer running Sunshine as a test says it answers, for the tests of
/// what the app does with one. It contacts nothing. As in GameStream, a
/// request whose task is cancelled throws `GameStreamError.cancelled`.
actor StandInSunshine: SunshineChecking, SunshinePairing {
    /// A request to pair, as the computer received it.
    struct Request: Equatable, Sendable {
        let id: UUID
        let host: String
        let port: UInt16
        let pin: String
    }

    /// What computers at any address say of themselves.
    private var info: Result<HostInfo, GameStreamError> = .failure(.unreachable)
    /// How a check of a pairing ends, or a request to pair.
    private var proof: Result<PairedComputer, GameStreamError> = .failure(.unreachable)
    /// Each request to pair, in order.
    private(set) var requests: [Request] = []
    /// Where each computer was asked what it is, in order.
    private(set) var asked: [String] = []
    /// The pairings checked, in order.
    private(set) var checked: [PairedComputer] = []

    func says(_ info: Result<HostInfo, GameStreamError>) {
        self.info = info
    }

    func proves(_ proof: Result<PairedComputer, GameStreamError>) {
        self.proof = proof
    }

    func info(host: String, port: UInt16) async throws(GameStreamError) -> HostInfo {
        asked.append("\(host):\(port)")
        return try answer(info)
    }

    func check(_ computer: PairedComputer, host: String, port: UInt16) async throws(GameStreamError) -> PairedComputer {
        checked.append(computer)
        return try answer(proof)
    }

    func find(_ computer: PairedComputer) async throws(GameStreamError) -> PairedComputer {
        checked.append(computer)
        return try answer(proof)
    }

    func pair(with id: UUID, host: String, port: UInt16, pin: String) async throws(GameStreamError) -> PairedComputer {
        requests.append(Request(id: id, host: host, port: port, pin: pin))
        return try answer(proof)
    }

    private func answer<Answer>(_ answer: Result<Answer, GameStreamError>) throws(GameStreamError) -> Answer {
        guard !Task.isCancelled else { throw .cancelled }
        return try answer.get()
    }
}

/// Made-up computers running Sunshine.
extension PairedComputer {
    static let linuxID = UUID(uuidString: "7D2F0C35-41B8-4E6A-8F19-C2A05B3E9D74")!
    /// This device's pairing with Linux PC, made at linux-pc.local.
    static let linux = computer(linuxID, named: "Linux PC", at: "linux-pc.local", pairing: 1)
    static let games = computer(UUID(uuidString: "E1A94B60-52C7-4D83-B0F6-3A8D7C19E542")!, named: "Games PC",
                                at: "games-pc.local", pairing: 2)

    /// A pairing whose key and certificate are made up. `pairing` tells one
    /// with the same computer from another.
    static func computer(_ id: UUID, named name: String, at host: String, pairing: UInt8,
                         port: UInt16 = 47989) -> PairedComputer {
        let device = UUID(uuid: (pairing, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        return PairedComputer(id: id, name: name, host: host, port: port, certificate: Data(name.utf8),
                              credentials: ClientCredentials(id: device, certificate: Data("Certificate".utf8),
                                                             privateKey: Data("Key".utf8)))
    }
}

extension HostInfo {
    /// What a computer says of itself: a Mac with Daylight says so.
    static func computer(_ id: UUID, named name: String = "Linux PC", isDaylight: Bool = false) throws -> HostInfo {
        try HostInfo(serverInfo: Data("""
            <?xml version="1.0" encoding="utf-8"?>
            <root status_code="200"><hostname>\(name)</hostname><appversion>7.1.431.-1</appversion>\
            <uniqueid>\(id.uuidString)</uniqueid><HttpsPort>47984</HttpsPort><currentgame>0</currentgame>\
            \(isDaylight ? "<DaylightHostVersion>1</DaylightHostVersion>" : "")</root>
            """.utf8))
    }
}
