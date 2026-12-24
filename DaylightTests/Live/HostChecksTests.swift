import DaylightPairing
import Foundation
import GameStream
import Testing
@testable import Daylight

/// Checks of whatever answers, each as what it is. Nothing here reaches a
/// network.
@MainActor
struct HostChecksTests {
    private let linux = PairedComputer.linux
    private let macs = StandInMacChecks()
    private let sunshine = StandInSunshine()
    private let store: SunshineStore
    private let checks: HostChecks

    init() throws {
        store = try SunshineStore(storage: StandInRecordStorage())
        try store.save(.linux)
        checks = HostChecks(macs: macs, sunshine: sunshine, pairings: store)
    }

    private var hosts: [PairedHost] { [LiveDiscovery.pairedStudio, PairedHost(linux)] }
    private let claim = CheckedHost.unpaired(HostClaim(id: PairedComputer.linuxID, name: "Linux PC"))

    @Test func aMacThatProvesItsPairingIsAskedNothingMore() async throws {
        await macs.answers(.success(.paired(LiveDiscovery.pairedStudio)))
        let checked = try await checks.check(among: hosts, host: "studio.local", port: 47989)
        #expect(checked == CheckedComputer(host: .paired(LiveDiscovery.pairedStudio), kind: .mac))
        #expect(await sunshine.asked.isEmpty)
        // It's never asked to prove a pairing the kit can't use.
        #expect(await macs.among == [[LiveDiscovery.pairedStudio]])
    }

    @Test(arguments: [(true, ComputerKind.mac), (false, .sunshine)])
    func tellsAnUnpairedMacFromAnotherComputer(isDaylight: Bool, kind: ComputerKind) async throws {
        let id = UUID()
        let claim = CheckedHost.unpaired(HostClaim(id: id, name: "New"))
        await macs.answers(.success(claim))
        await sunshine.says(.success(try .computer(id, isDaylight: isDaylight)))
        let checked = try await checks.check(among: hosts, host: "new.local", port: 48989)
        #expect(checked == CheckedComputer(host: claim, kind: kind))
        #expect(await sunshine.asked == ["new.local:48989"])
    }

    @Test func aSunshineComputerProvesItsOwnPairing() async throws {
        let found = linux.updated(name: "Office PC", host: "linux-pc.local", port: 47989, lastIPv4: "192.168.1.30")
        await macs.answers(.success(claim))
        await sunshine.says(.success(try .computer(linux.id)))
        await sunshine.proves(.success(found))
        let checked = try await checks.check(among: hosts, host: "linux-pc.local", port: 47989)
        #expect(checked == CheckedComputer(host: .paired(PairedHost(found)), kind: .sunshine))
        #expect(await sunshine.checked == [linux])
    }

    @Test(arguments: [GameStreamError.notPaired, .unverified, .unreachable, .timedOut])
    func oneThatDoesNotProveItHasOnlyClaimedTheID(_ error: GameStreamError) async throws {
        await macs.answers(.success(claim))
        await sunshine.says(.success(try .computer(linux.id)))
        await sunshine.proves(.failure(error))
        let checked = try await checks.check(among: hosts, host: "linux-pc.local", port: 47989)
        #expect(checked == CheckedComputer(host: claim, kind: .sunshine))
    }

    /// Otherwise pairing with it could put a Sunshine pairing in place of
    /// the Mac's.
    @Test func aComputerThatOnlyClaimsAPairedMacsIDStaysAMac() async throws {
        let claim = CheckedHost.unpaired(HostClaim(id: LiveDiscovery.studio.id, name: "Studio Mac"))
        await macs.answers(.success(claim))
        await sunshine.says(.success(try .computer(LiveDiscovery.studio.id)))
        let checked = try await checks.check(among: hosts, host: "studio.local", port: 47989)
        #expect(checked == CheckedComputer(host: claim, kind: .mac))
    }

    @Test func oneThatSaysTooLittleToBeSunshineIsLeftToPairAsAMac() async throws {
        await macs.answers(.success(claim))
        await sunshine.says(.failure(.invalidReply))
        #expect(try await checks.check(among: hosts, host: "linux-pc.local", port: 47989).kind == .mac)
    }

    @Test func anotherComputerAnsweringTheSecondQuestionIsNoAnswer() async throws {
        await macs.answers(.success(claim))
        await sunshine.says(.success(try .computer(UUID())))
        await #expect(throws: HostCheckError.notFound) {
            try await checks.check(among: hosts, host: "linux-pc.local", port: 47989)
        }
    }

    @Test(arguments: [
        (GameStreamError.unreachable, HostCheckError.notFound), (.timedOut, .notFound), (.refused(503), .notFound),
        (.localNetworkDenied, .localNetworkDenied), (.cancelled, .cancelled), (.failed, .failed),
    ])
    func saysWhyACheckDidNotFinish(_ error: GameStreamError, _ expected: HostCheckError) async throws {
        await macs.answers(.success(claim))
        await sunshine.says(.failure(error))
        await #expect(throws: expected) { try await checks.check(among: hosts, host: "linux-pc.local", port: 47989) }
    }

    @Test func aFailedCheckOfAMacIsPassedOn() async {
        await macs.answers(.failure(.notFound))
        await #expect(throws: HostCheckError.notFound) {
            try await checks.check(among: hosts, host: "studio.local", port: 47989)
        }
        #expect(await sunshine.asked.isEmpty)
    }

    @Test func looksForEachPairingWithTheClientThatMadeIt() async throws {
        let found = linux.updated(name: "Linux PC", host: "linux-pc.local", port: 47989, lastIPv4: "192.168.1.31")
        await sunshine.proves(.success(found))
        #expect(try await checks.find(PairedHost(linux)) == PairedHost(found))
        #expect(await macs.looked.isEmpty)

        #expect(try await checks.find(LiveDiscovery.pairedStudio) == LiveDiscovery.pairedStudio)
        #expect(await macs.looked == [LiveDiscovery.pairedStudio])

        await sunshine.proves(.failure(.notPaired))
        await #expect(throws: HostCheckError.notFound) { try await checks.find(PairedHost(linux)) }
    }
}

/// DaylightPairing's checks, answering as a test says. A Mac it looks for
/// is always there.
private actor StandInMacChecks: MacChecking {
    private var answer: Result<CheckedHost, HostCheckError> = .failure(.notFound)
    private(set) var among: [[PairedHost]] = []
    private(set) var looked: [PairedHost] = []

    func answers(_ answer: Result<CheckedHost, HostCheckError>) {
        self.answer = answer
    }

    func find(_ host: PairedHost) async throws(HostCheckError) -> PairedHost {
        looked.append(host)
        return host
    }

    func check(among hosts: [PairedHost], host: String, port: UInt16) async throws(HostCheckError) -> CheckedHost {
        among.append(hosts)
        return try answer.get()
    }
}
