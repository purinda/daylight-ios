import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import Daylight
@testable import GameStream

/// Connecting to a computer running Sunshine, on a stand-in for GameStream.
/// Nothing reaches a network or the audio session.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SunshineConnectionTests {
    private static let linux = NearbyMac(id: MacID(host: PairedComputer.linuxID), name: "Linux PC",
                                         hostName: "linux-pc.local", isPaired: true, kind: .sunshine)

    /// The service on stand-ins, paired with Linux PC.
    @MainActor
    private final class Rig {
        let desktops = StandInDesktops()
        let output = StandInOutput()
        let deadline = StandInDeadline()
        let time = StandInTime()
        let center = NotificationCenter()
        let ends = Reports<SessionEnd>()
        let store: SunshineStore
        let sound: DesktopSound
        var playsSound = true
        private(set) lazy var service = SunshineConnectionService(
            store: store, desktops: desktops, sound: sound, playsSound: { [unowned self] in playsSound }, allowsHEVC: true,
            time: time, center: center, pause: { [deadline] in try await deadline.pause($0) })

        init() throws {
            store = try SunshineStore(storage: StandInRecordStorage())
            try store.save(.linux)
            sound = DesktopSound(output: output, center: center)
        }

        func connect(_ route: ConnectionRoute = .local(linux),
                     picture: PictureSettings = PictureSettings()) async throws -> any DesktopSession {
            try await service.connect(route, picture: picture, ended: ends.report)
        }
    }

    // MARK: Opening

    @Test(arguments: [true, false])
    func asksForTheDesktopAsItsSettingsSay(playsSound: Bool) async throws {
        let rig = try Rig()
        rig.playsSound = playsSound
        let picture = PictureSettings(resolution: .qhd, bitrate: .manual(mbps: 47))
        let session = try await rig.connect(picture: picture)
        #expect(rig.desktops.calls.map(\.computer) == [.linux])
        #expect(rig.desktops.calls.map(\.request) == [DesktopRequest(width: 2560, height: 1440, frameRate: 60, kilobits: 47_000,
                                                                      allowsHEVC: true, playsSound: playsSound)])
        #expect(session.pictureSize == CGSize(width: 2560, height: 1440) && session.pictures != nil && session.takesInput)
    }

    @Test func opensNothingItCannot() async throws {
        let rig = try Rig()
        var unproved = Self.linux
        unproved.isPaired = false
        let stranger = NearbyMac(id: MacID(host: UUID()), name: "Other", hostName: "other.local", isPaired: true, kind: .sunshine)
        let onAccount = AccountMac(id: Self.linux.id, name: "Linux PC", isOnline: true)
        for route in [ConnectionRoute.local(unproved), .local(stranger), .internet(onAccount)] {
            await #expect(throws: ConnectionFailure.notFound) { _ = try await rig.connect(route) }
        }
        await #expect(throws: ConnectionFailure.unsupported) {
            _ = try await rig.connect(picture: PictureSettings(bitrate: .manual(mbps: 400)))
        }
        #expect(rig.desktops.calls.isEmpty)
    }

    @Test(arguments: [
        (DesktopError.host(.unreachable), ConnectionFailure.notFound), (.host(.timedOut), .notFound),
        (.host(.invalidReply), .notFound), (.host(.refused(500)), .notFound), (.host(.unverified), .notFound),
        (.host(.notPaired), .notPaired), (.host(.failed), .desktopDidNotStart), (.otherAppRunning, .otherAppRunning),
        (.didNotStart(.noDesktop), .desktopDidNotStart), (.didNotStart(.refused(503)), .desktopDidNotStart),
        (.didNotStart(.library(stage: 1, code: 2)), .desktopDidNotStart),
    ])
    func saysWhyItCouldNotOpen(_ error: DesktopError, _ told: ConnectionFailure) async throws {
        let rig = try Rig()
        rig.desktops.answer = .fail(error)
        await #expect(throws: told) { _ = try await rig.connect() }
    }

    @Test func localNetworkBeingOffIsntAConnectionFailure() async throws {
        let rig = try Rig()
        rig.desktops.answer = .fail(.host(.localNetworkDenied))
        await #expect(throws: LocalNetworkDenied()) { _ = try await rig.connect() }
    }

    @Test func givesUpAtTheDeadline() async throws {
        let rig = try Rig()
        rig.desktops.answer = .hold
        rig.deadline.runOut()
        await #expect(throws: ConnectionFailure.desktopDidNotStart) { _ = try await rig.connect() }
        #expect(rig.deadline.asked == [.seconds(35)])
    }

    @Test func waitsForItsTurnBeforeTheTimeRuns() async throws {
        let rig = try Rig()
        rig.desktops.answer = .hold
        rig.desktops.begins = false
        let connecting = Task { _ = try await rig.connect() }
        while rig.desktops.calls.isEmpty { await Task.yield() }
        try await Task.sleep(for: .milliseconds(20))
        #expect(rig.deadline.asked.isEmpty)
        connecting.cancel()
        await #expect(throws: CancellationError.self) { try await connecting.value }
    }

    @Test func stopsADesktopThatOpensAsItsCancelled() async throws {
        let rig = try Rig()
        rig.desktops.answer = .openWhenCancelled
        let connecting = Task { _ = try await rig.connect() }
        while rig.desktops.calls.isEmpty { await Task.yield() }
        connecting.cancel()
        await #expect(throws: CancellationError.self) { try await connecting.value }
        #expect(rig.desktops.opened.map(\.stops) == [1])
    }

    // MARK: Ending

    @Test(arguments: [(DesktopEnd.byHost, SessionEnd.endedByHost), (.lost, .lost)])
    func reportsOneEndingAndStopsTheSound(_ end: DesktopEnd, _ told: SessionEnd) async throws {
        let rig = try Rig()
        let session = try await rig.connect()
        rig.desktops.end(end)
        rig.desktops.end(end)
        #expect(try await rig.ends.next() == told)
        try await Task.sleep(for: .milliseconds(20))
        await rig.sound.untilIdle()
        #expect(rig.ends.count == 1)
        #expect(rig.desktops.opened[0].audio.log == ["start", "stop"] && rig.output.log == ["activate", "deactivate"])
        session.send(KeyboardInput.text("a"))
        #expect(rig.desktops.opened[0].sent.isEmpty)
    }

    @Test(arguments: [true, false])
    func endsWhenDisconnectedOrLetGoOf(disconnects: Bool) async throws {
        let rig = try Rig()
        var session: (any DesktopSession)? = try await rig.connect()
        if disconnects { session?.disconnect() }
        session = nil
        rig.desktops.end(.lost)
        try await Task.sleep(for: .milliseconds(20))
        await rig.sound.untilIdle()
        #expect(rig.desktops.opened[0].stops == 1 && rig.ends.count == 0)
        #expect(rig.desktops.opened[0].audio.log == ["start", "stop"])
    }

    @Test func leavesTheAudioSessionAloneWithSoundOff() async throws {
        let rig = try Rig()
        rig.playsSound = false
        try await rig.connect().disconnect()
        await rig.sound.untilIdle()
        #expect(rig.output.log.isEmpty)
    }

    @Test func finishesInTheBackground() async throws {
        let rig = try Rig()
        let leave = { rig.center.post(name: UIApplication.didEnterBackgroundNotification, object: nil) }
        _ = rig.service
        leave()
        #expect(rig.time.begun == 0)
        let session = try await rig.connect()
        leave()
        #expect(rig.time.begun == 1 && rig.time.ended == 0)
        session.disconnect()
        while rig.time.ended == 0 { await Task.yield() }
        leave()
        #expect(rig.time.begun == 1 && rig.time.ended == 1)
    }

    @Test func endsItsBackgroundTimeOnceWhenItRunsOut() async throws {
        let rig = try Rig()
        let session = try await rig.connect()
        rig.center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        rig.time.expire()
        #expect(rig.time.ended == 1)
        session.disconnect()
        try await Task.sleep(for: .milliseconds(20))
        #expect(rig.time.ended == 1)
    }

    // MARK: Which service

    @Test func eachKindOfComputerHasItsOwnService() async throws {
        let macID = UUID()
        let mac = NearbyMac(id: MacID(host: macID), name: "Studio Mac", hostName: "studio.local", isPaired: true)
        let store = DevicePairings(macs: StandInPairings([]), sunshine: try Rig().store)
        let (macs, sunshine) = (FakeConnectionService(), FakeConnectionService())
        let both = ComputerConnections(macs: macs, sunshine: sunshine, store: store)
        let onAccount = AccountMac(id: Self.linux.id, name: "Linux PC", isOnline: true)
        // What a computer says it is doesn't decide.
        var claims = Self.linux
        claims.kind = .mac
        for route in [ConnectionRoute.local(mac), .local(claims), .internet(onAccount)] {
            _ = try await both.connect(route, picture: PictureSettings()) { _ in }
        }
        #expect(macs.routes == [.local(mac), .internet(onAccount)] && sunshine.routes == [.local(claims)])
    }
}
