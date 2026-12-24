import Foundation
import Testing
@testable import GameStream

@Suite(.timeLimit(.minutes(1)))
struct DesktopLaunchTests {
    private let client = GameStreamClient(deviceName: "Daylight on iPhone", timeout: .seconds(5))

    private static func request(width: Int = 1920, height: Int = 1080, frameRate: Int = 60, kilobits: Int = 20_000,
                                playsSound: Bool = true) -> DesktopRequest {
        DesktopRequest(width: width, height: height, frameRate: frameRate, kilobits: kilobits,
                       allowsHEVC: true, playsSound: playsSound)
    }

    /// A host this device has paired with. It answers while this exists.
    private final class Paired: Sendable {
        let host: StandInHost
        let computer: PairedComputer
        private let before: Int

        init(_ change: @Sendable (inout StandInHost.Desktop) -> Void = { _ in }) async throws {
            host = try StandInHost()
            computer = try await host.pair()
            host.setDesktop(change)
            before = host.history.count
        }

        /// The requests it had since pairing.
        var history: [String] { Array(host.history.dropFirst(before)) }

        func launch(_ request: DesktopRequest = request(),
                    timeout: Duration = .seconds(30)) async throws(DesktopError) -> DesktopLaunch {
            try await GameStreamClient(deviceName: "Daylight on iPhone")
                .launchDesktop(on: computer, request, timeout: timeout)
        }
    }

    @Test func startsTheDesktop() async throws {
        let paired = try await Paired()
        let launch = try await paired.launch()
        #expect(paired.history == ["/serverinfo", "TLS /serverinfo", "TLS /applist", "TLS /launch"])
        #expect(launch.isFresh && launch.address == "127.0.0.1" && launch.codecs == 769)
        #expect(launch.protocolVersion == "7.1.431.-1" && launch.gfeVersion == "3.23.0.74")
        #expect(launch.sessionURL == "rtsp://127.0.0.1:48010")

        let query = try #require(paired.host.launchQueries.first)
        #expect(query["appid"] == "42" && query["mode"] == "1920x1080x60" && query["corever"] == "1")
        #expect(query["localAudioPlayMode"] == "0" && query["surroundAudioInfo"] == "196610")
        #expect(query["rikey"] == launch.key.hex && launch.key.count == 16)
        let id = try #require(query["rikeyid"].flatMap { Int32($0) })
        #expect(launch.iv == withUnsafeBytes(of: id.bigEndian) { Data($0) } + Data(count: 12))
    }

    @Test func returnsToARunningDesktop() async throws {
        let paired = try await Paired { $0.running = 42 }
        let launch = try await paired.launch()
        #expect(!launch.isFresh)
        #expect(paired.history == ["/serverinfo", "TLS /serverinfo", "TLS /applist", "TLS /serverinfo", "TLS /resume"])
        #expect(paired.host.launchQueries.count == 1)
    }

    @Test func leavesTheComputersSoundOnWhenNoneIsWantedHere() async throws {
        let paired = try await Paired()
        // Started, and then returned to.
        for _ in 0..<2 { _ = try await paired.launch(Self.request(playsSound: false)) }
        #expect(paired.host.launchQueries.map { $0["localAudioPlayMode"] } == ["1", "1"])
    }

    @Test func usesANewKeyEachTime() async throws {
        let paired = try await Paired()
        for _ in 0..<2 { _ = try await paired.launch() }
        #expect(Set(paired.host.launchQueries.map { $0["rikey"] }).count == 2)
        #expect(Set(paired.host.launchQueries.map { $0["rikeyid"] }).count == 2)
    }

    @Test func startsADesktopThatEndedMeanwhile() async throws {
        let paired = try await Paired { ($0.running, $0.runningAfterList) = (42, 0) }
        #expect(try await paired.launch().isFresh)
        #expect(paired.history.last == "TLS /launch")
    }

    @Test(arguments: [(7, nil), (42, 7)] as [(Int, Int?)])
    func leavesAnotherApplicationAlone(running: Int, afterList: Int?) async throws {
        let paired = try await Paired { ($0.running, $0.runningAfterList) = (running, afterList) }
        await #expect(throws: DesktopError.otherAppRunning) {
            try await paired.launch()
        }
        #expect(paired.host.launchQueries.isEmpty)
    }

    @Test(arguments: [([("Steam", "7")], DesktopError.Cause.noDesktop), ([("Desktop", "1"), ("desktop", "2")], .noDesktop),
                      ([], .noDesktop), ([("Steam", "42"), ("Desktop", "42")], .invalidReply),
                      ([("Desktop", "0")], .invalidReply), ([("Desktop", "x")], .invalidReply)]
        as [([(String, String)], DesktopError.Cause)])
    func needsOneDesktop(_ apps: [(String, String)], _ cause: DesktopError.Cause) async throws {
        let paired = try await Paired { $0.apps = apps }
        await #expect(throws: DesktopError.didNotStart(cause)) {
            try await paired.launch()
        }
        #expect(paired.host.launchQueries.isEmpty)
    }

    @Test(arguments: [("768", "7.1.431.-1"), ("", "7.1.431.-1"), ("769", "7.1.430.0"), ("769", "7.0.999.0")])
    func needsAPictureItCanShow(codecs: String, version: String) async throws {
        let paired = try await Paired { ($0.codecs, $0.version) = (codecs, version) }
        await #expect(throws: DesktopError.didNotStart(.unsupported)) {
            try await paired.launch()
        }
        #expect(paired.host.launchQueries.isEmpty)
    }

    @Test(arguments: [request(width: 1921), request(height: 0), request(width: 4098), request(frameRate: 0),
                      request(frameRate: 241), request(kilobits: 0), request(kilobits: 500_001)])
    func asksNothingForASizeItCannotShow(_ request: DesktopRequest) async throws {
        let paired = try await Paired()
        await #expect(throws: DesktopError.didNotStart(.unsupported)) {
            try await paired.launch(request)
        }
        #expect(paired.history.isEmpty)
    }

    @Test(arguments: [(400, DesktopError.didNotStart(.refused(400))), (503, .didNotStart(.refused(503))),
                      (401, .host(.notPaired))])
    func saysWhyTheDesktopWasRefused(status: Int, error: DesktopError) async throws {
        let paired = try await Paired { $0.launchStatus = status }
        await #expect(throws: error) { try await paired.launch() }
    }

    @Test(arguments: ["<resume>1</resume>", "<gamesession>0</gamesession>", "",
                      "<gamesession>1</gamesession><sessionUrl0>http://127.0.0.1:1</sessionUrl0>",
                      "<gamesession>1</gamesession><sessionUrl0>rtsp://127.0.0.1</sessionUrl0>",
                      "<gamesession>1</gamesession><sessionUrl0>rtsp://a@127.0.0.1:1</sessionUrl0>",
                      "<gamesession>1</gamesession><sessionUrl0>rtsp://127.0.0.1:1/x</sessionUrl0>"])
    func refusesAnAnswerThatDoesNotFit(_ reply: String) async throws {
        let paired = try await Paired { $0.launchReply = reply }
        await #expect(throws: DesktopError.didNotStart(.invalidReply)) {
            try await paired.launch()
        }
    }

    @Test func asksToStartOnlyOnceWhenTheAnswerIsLost() async throws {
        let paired = try await Paired { $0.losesLaunchReply = true }
        await #expect(throws: DesktopError.didNotStart(.noAnswer)) {
            try await paired.launch(timeout: .milliseconds(300))
        }
        #expect(paired.history.count { $0 == "TLS /launch" } == 1)
        // The next try finds the desktop running.
        paired.host.setDesktop { $0.losesLaunchReply = false }
        #expect(try await !paired.launch().isFresh)
    }

    @Test func triesTheNameWhenTheLastAddressIsNoLongerIts() async throws {
        let paired = try await Paired()
        // Another computer has the address now.
        let other = try StandInHost()
        let moved = paired.computer.updated(name: paired.computer.name, host: "localhost", port: paired.host.port, lastIPv4: "127.0.0.2")
        #expect(try await GameStreamClient(deviceName: "test", timeout: .milliseconds(500))
            .launchDesktop(on: moved, Self.request()).address == "127.0.0.1")
        let taken = paired.computer.updated(name: paired.computer.name, host: "127.0.0.1", port: other.port, lastIPv4: nil)
        await #expect(throws: DesktopError.host(.unverified)) {
            try await client.launchDesktop(on: taken, Self.request())
        }
        #expect(other.launchQueries.isEmpty)
    }

    @Test(arguments: [StandInHost.Behavior.removedDevice, .refusesDevice])
    func saysWhenItWasRemoved(_ behavior: StandInHost.Behavior) async throws {
        let paired = try await Paired()
        paired.host.behave(behavior)
        await #expect(throws: DesktopError.host(.notPaired)) {
            try await paired.launch()
        }
    }

    @Test func quitsEvenInACancelledTask() async throws {
        let paired = try await Paired()
        let launch = try await paired.launch()
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            await client.quitDesktop(launch, on: paired.computer)
        }
        task.cancel()
        await task.value
        #expect(paired.history.last == "TLS /cancel")
    }

    @Test func neverPrintsTheKey() async throws {
        let paired = try await Paired()
        let launch = try await paired.launch()
        var dumped = ""
        dump(launch, to: &dumped)
        for text in ["\(launch)", String(reflecting: launch), dumped] {
            #expect(!text.contains(launch.key.hex) && !text.contains("16 bytes"))
        }
    }
}
