import Foundation
import Testing
@testable import GameStream

@Suite(.timeLimit(.minutes(1)))
struct PairingTests {
    private let client = GameStreamClient(deviceName: "Daylight on iPhone", timeout: .seconds(5))

    @Test func pairsAndThenProvesWhoItIs() async throws {
        let host = try StandInHost()
        let computer = try await host.pair()
        #expect(computer.id == host.id)
        #expect(computer.name == "gaming-pc")
        #expect(computer.host == "127.0.0.1" && computer.port == host.port && computer.lastIPv4 == "127.0.0.1")
        #expect(host.history == ["/serverinfo", "/pair", "/pair", "/pair", "/pair", "TLS /pair", "TLS /serverinfo"])
        // A host that lists the devices asking to pair shows this name.
        #expect(host.deviceNames == ["Daylight on iPhone"])
        let checked = try await client.check(computer, host: "127.0.0.1", port: host.port)
        #expect(checked == computer)
    }

    @Test func staysPairedOnceKept() async throws {
        let host = try StandInHost()
        let kept = try PropertyListEncoder().encode(try await host.pair())
        let computer = try PropertyListDecoder().decode(PairedComputer.self, from: kept)
        #expect(try await client.check(computer, host: "127.0.0.1", port: host.port) == computer)
    }

    @Test(arguments: [(StandInHost.Behavior.wrongPIN, GameStreamError.wrongPIN), (.badSignature, .unverified),
                      (.refusesPairing(408), .pinExpired), (.refusesPairing(409), .busy), (.refusesPairing(503), .busy),
                      (.refusesPairing(400), .declined), (.changesID, .unverified), (.removedDevice, .notPaired),
                      (.olderDaylight, .daylightMac)])
    func saysWhyItDidNotPair(_ behavior: StandInHost.Behavior, _ error: GameStreamError) async throws {
        let host = try StandInHost()
        host.behave(behavior)
        await #expect(throws: error) { try await host.pair() }
    }

    @Test func asksTheHostToForgetAFailedRequest() async throws {
        let host = try StandInHost()
        host.behave(.wrongPIN)
        await #expect(throws: GameStreamError.wrongPIN) { try await host.pair() }
        #expect(host.history.last == "/unpair")
        #expect(!host.history.contains("TLS /pair"))
        // The next request isn't taken for the failed one.
        host.behave(.normal)
        _ = try await host.pair()
    }

    @Test func refusesAnotherCertificateOverTLS() async throws {
        let host = try StandInHost(swapsCertificate: true)
        await #expect(throws: GameStreamError.unverified) { try await host.pair() }
        #expect(host.history.last == "/unpair")
    }

    @Test func cancellingWithdrawsTheRequest() async throws {
        let host = try StandInHost()
        host.behave(.waitsForPIN)
        let pairing = Task { try await host.pair() }
        await host.untilWaitingForPIN()
        pairing.cancel()
        await #expect(throws: GameStreamError.cancelled) { try await pairing.value }
        #expect(host.history == ["/serverinfo", "/pair", "/unpair"])
    }

    @Test func expiresWhenNobodyEntersThePIN() async throws {
        let host = try StandInHost()
        host.behave(.waitsForPIN)
        await #expect(throws: GameStreamError.pinExpired) { try await host.pair(pinTime: .milliseconds(300)) }
        #expect(host.history.last == "/unpair")
    }

    @Test func aCloseAtThePINDeadlineCountsAsExpiry() {
        let deadline = ContinuousClock.now
        #expect(GameStreamError.unreachable.waitingForPIN(until: deadline) == .pinExpired)
        #expect(GameStreamError.cancelled.waitingForPIN(until: deadline) == .cancelled)
        #expect(GameStreamError.localNetworkDenied.waitingForPIN(until: deadline) == .localNetworkDenied)
        #expect(GameStreamError.wrongPIN.waitingForPIN(until: deadline) == .wrongPIN)
    }

    @Test func neverSendsAnAlreadyExpiredPIN() async throws {
        let host = try StandInHost()
        host.behave(.dropsPINRequest(lookupDelay: 0.1))
        await #expect(throws: GameStreamError.pinExpired) { try await host.pair(pinTime: .milliseconds(50)) }
        #expect(host.history == ["/serverinfo"])
    }

    @Test func aConnectionLostBeforeTheDeadlineIsNotAnExpiredPIN() async throws {
        let host = try StandInHost()
        host.behave(.dropsPINRequest(lookupDelay: 0))
        await #expect(throws: GameStreamError.unreachable) { try await host.pair() }
        #expect(host.history == ["/serverinfo", "/pair", "/unpair"])
    }

    @Test func neverAsksAnotherComputer() async throws {
        let host = try StandInHost()
        await #expect(throws: GameStreamError.unreachable) { try await host.pair(id: UUID()) }
        #expect(host.history == ["/serverinfo"])
    }

    @Test func leavesAMacToItsOwnPairing() async throws {
        let host = try StandInHost()
        host.behave(.daylight)
        await #expect(throws: GameStreamError.daylightMac) { try await host.pair() }
        #expect(host.history == ["/serverinfo"])
    }

    @Test(arguments: [(StandInHost.Behavior.removedDevice, GameStreamError.notPaired), (.refusesDevice, .notPaired),
                      (.changesID, .unverified)])
    func noticesWhenAPairingIsGone(_ behavior: StandInHost.Behavior, _ error: GameStreamError) async throws {
        let host = try StandInHost()
        let computer = try await host.pair()
        host.behave(behavior)
        await #expect(throws: error) { try await client.check(computer, host: "127.0.0.1", port: host.port) }
    }

    @Test func neverTakesAnotherComputerForAPairedOne() async throws {
        let host = try StandInHost(), other = try StandInHost()
        let computer = try await host.pair()
        await #expect(throws: GameStreamError.unverified) {
            try await client.check(computer, host: "127.0.0.1", port: other.port)
        }
        // It gave another ID, so it never saw this device's certificate.
        #expect(other.history == ["/serverinfo"])
    }

    @Test func findsAComputerAtItsLastAddressWhenItsNameLeadsNowhere() async throws {
        let host = try StandInHost()
        var computer = try await host.pair()
        computer.host = "nowhere.invalid"
        let found = try await GameStreamClient(deviceName: "Test", timeout: .seconds(1)).find(computer)
        #expect(found == computer)
    }

    @Test func neverPrintsItsKey() async throws {
        let computer = try await StandInHost().pair()
        var text = ""
        dump(computer, to: &text)
        #expect(text + "\(computer)" + String(reflecting: computer) ==
            "- PairedComputer(\(computer.id))\n" + "PairedComputer(\(computer.id))" + "PairedComputer(\(computer.id))")
    }

    @Test func namesSunshinesWebPage() {
        #expect(GameStreamClient.webPage(host: "gaming-pc-2.local", port: 47989) == "https://gaming-pc-2.local:47990")
        #expect(GameStreamClient.webPage(host: "10.0.0.2", port: 50000) == "https://10.0.0.2:50001")
    }
}
