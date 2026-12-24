import Foundation
import GameStreamCore
import os
import Testing
@testable import GameStream

/// The streaming library has one connection for the whole process, so
/// everything that uses it runs in turn.
@Suite(.serialized, .timeLimit(.minutes(1)))
struct DesktopStreamTests {
    private static func request(playsSound: Bool) -> DesktopRequest {
        DesktopRequest(width: 1920, height: 1080, frameRate: 60, kilobits: 20_000,
                       allowsHEVC: true, playsSound: playsSound)
    }

    /// A paired host, the library, and how each desktop ended.
    private final class Fixture: Sendable {
        let host: StandInHost
        let computer: PairedComputer
        let library: ScriptedLibrary
        private let streams: DesktopStreams
        private let endings = OSAllocatedUnfairLock(initialState: [DesktopEnd]())
        private let before: Int

        init(_ library: ScriptedLibrary, driver: CoreDriver? = nil,
             _ change: @Sendable (inout StandInHost.Desktop) -> Void = { _ in }) async throws {
            self.library = library
            host = try StandInHost()
            computer = try await host.pair()
            host.setDesktop(change)
            before = host.history.count
            streams = DesktopStreams(client: GameStreamClient(deviceName: "test"), driver: driver ?? library.driver)
        }

        var ended: [DesktopEnd] { endings.withLock { $0 } }
        /// The requests that started or ended a desktop.
        var requests: [String] {
            host.history.dropFirst(before).filter { ["TLS /launch", "TLS /resume", "TLS /cancel"].contains($0) }
        }

        func open(playsSound: Bool = true, began: @escaping @Sendable () -> Void = {}) async throws(DesktopError) -> DesktopStream {
            try await streams.open(computer, request(playsSound: playsSound), began: began) { [endings] end in endings.withLock { $0.append(end) } }
        }
    }

    private static func pictures(_ count: Int = 1) throws -> [Data] { try EncodedPictures.make(count: count) }

    @Test func opensOnceItsFirstPictureHasCome() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: Self.pictures(2)))
        let stream = try await fixture.open()
        #expect(stream.pictureSize == CGSize(width: 320, height: 240))
        let shown = OSAllocatedUnfairLock(initialState: 0)
        stream.pictures.show { _ in shown.withLock { $0 += 1 } }
        #expect(shown.withLock { $0 } == 1)

        let asked = fixture.library.configuration
        let query = try #require(fixture.host.launchQueries.first)
        #expect(asked.width == 1920 && asked.height == 1080 && asked.fps == 60 && asked.bitrate == 20_000)
        #expect(asked.audioConfiguration == 0x302CA && asked.encryptionFlags == -1)
        #expect(asked.supportedVideoFormats == VIDEO_FORMAT_H264 | VIDEO_FORMAT_H265)
        #expect(withUnsafeBytes(of: asked.remoteInputAesKey) { Data($0) }.hex == query["rikey"])

        stream.stop()
        stream.stop()
        await DesktopStreams.untilIdle()
        #expect(fixture.library.history == ["start", "stop"])
        // The desktop was seen, so it's left running to return to.
        #expect(fixture.requests == ["TLS /launch"] && fixture.ended.isEmpty)
    }

    @Test func asksForAWholePictureWhenOneIsDamaged() async throws {
        let pictures = try Self.pictures(2)
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: [pictures[0]]))
        let stream = try await fixture.open()
        #expect(fixture.library.submit(Data([0, 0, 1, 0x41])) == DR_NEED_IDR)
        #expect(fixture.library.submit(pictures[1]) == DR_NEED_IDR)
        #expect(fixture.library.submit(pictures[0]) == DR_OK)
        stream.stop()
        await DesktopStreams.untilIdle()
        // Nothing takes it any more, and there's nothing to ask for.
        #expect(fixture.library.submit(pictures[0]) == DR_OK)
    }

    @Test func offersHEVCOnlyToAComputerThatHasIt() async throws {
        let library = ScriptedLibrary(.connects, pictures: try Self.pictures(), format: VIDEO_FORMAT_H265)
        // It can send HEVC in ten bits, but not plain.
        let fixture = try await Fixture(library) { $0.codecs = "513" }
        await #expect(throws: DesktopError.didNotStart(.library(stage: STAGE_PLATFORM_INIT, code: -2))) {
            try await fixture.open()
        }
        #expect(library.configuration.supportedVideoFormats == VIDEO_FORMAT_H264)
        await DesktopStreams.untilIdle()
    }

    @Test(arguments: [(0, DesktopEnd.byHost), (-100, .lost), (5, .lost)] as [(Int32, DesktopEnd)])
    func saysHowItEndedAndLetsGo(code: Int32, end: DesktopEnd) async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: Self.pictures()))
        let stream = try await fixture.open()
        fixture.library.end(code)
        fixture.library.end(-101)
        // Nobody stops it, and it still ends whole.
        await DesktopStreams.untilIdle()
        #expect(fixture.ended == [end] && fixture.library.history == ["start", "stop"])
        withExtendedLifetime(stream) {}
        // So the next can open.
        try await fixture.open().stop()
        await DesktopStreams.untilIdle()
        #expect(fixture.requests == ["TLS /launch", "TLS /resume"])
    }

    @Test func endsWhenNobodyHoldsIt() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: Self.pictures()))
        _ = try await fixture.open()
        await DesktopStreams.untilIdle()
        #expect(fixture.library.history == ["start", "stop"] && fixture.ended.isEmpty)
    }

    @Test func quitsADesktopThatNeverShowed() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.fails(stage: STAGE_CONTROL_STREAM_START, code: 60)))
        await #expect(throws: DesktopError.didNotStart(.library(stage: STAGE_CONTROL_STREAM_START, code: 60))) {
            try await fixture.open()
        }
        await DesktopStreams.untilIdle()
        // The library undoes a start that failed.
        #expect(fixture.library.history == ["start"])
        #expect(fixture.requests == ["TLS /launch", "TLS /cancel"])
    }

    @Test func leavesADesktopItReturnedToRunning() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.fails(stage: 4, code: 1))) { $0.running = 42 }
        await #expect(throws: DesktopError.self) { try await fixture.open() }
        await DesktopStreams.untilIdle()
        #expect(fixture.requests == ["TLS /resume"])
    }

    @Test func failsWhenItEndsBeforeAnyPicture() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects))
        let opening = Task { () -> DesktopError? in
            do throws(DesktopError) { _ = try await fixture.open(); return nil } catch { return error }
        }
        await fixture.library.until("start")
        fixture.library.end(ML_ERROR_UNEXPECTED_EARLY_TERMINATION)
        #expect(await opening.value == .didNotStart(.ended(ML_ERROR_UNEXPECTED_EARLY_TERMINATION)))
        await DesktopStreams.untilIdle()
        #expect(fixture.library.history == ["start", "stop"] && fixture.ended.isEmpty)
        #expect(fixture.requests == ["TLS /launch", "TLS /cancel"])
    }

    // A start that connects all the same has to be stopped.
    @Test(arguments: [(.blocks, ["start", "start", "stop"]), (.forgetsAnInterrupt, ["start", "start", "stop"]),
                      (.connectsLate, ["start", "stop", "start", "stop"])]
        as [(ScriptedLibrary.Start, [String])])
    func putsThingsRightBehindACancel(_ start: ScriptedLibrary.Start, _ history: [String]) async throws {
        let pictures = try Self.pictures()
        let fixture = try await Fixture(ScriptedLibrary(start, .connects, pictures: pictures))
        let opening = Task { () -> DesktopError? in
            do throws(DesktopError) { _ = try await fixture.open(); return nil } catch { return error }
        }
        await fixture.library.until("start")
        opening.cancel()
        #expect(await opening.value == .host(.cancelled))
        // The next begins only once the first was quit.
        let stream = try await fixture.open()
        #expect(fixture.requests == ["TLS /launch", "TLS /cancel", "TLS /launch"])
        stream.stop()
        await DesktopStreams.untilIdle()
        #expect(fixture.library.history == history)
    }

    @Test func waitsItsTurnAndCanGiveUpMeanwhile() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: Self.pictures()))
        let first = try await fixture.open()
        let hasBegun = OSAllocatedUnfairLock(initialState: false)
        let second = Task { () -> DesktopError? in
            do throws(DesktopError) {
                _ = try await fixture.open { hasBegun.withLock { $0 = true } }
                return nil
            } catch { return error }
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(!hasBegun.withLock { $0 })
        second.cancel()
        #expect(await second.value == .host(.cancelled))
        first.stop()
        await DesktopStreams.untilIdle()
        #expect(!hasBegun.withLock { $0 } && fixture.requests == ["TLS /launch"])
    }

    @Test func ignoresALateEndingOfTheOneBefore() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: Self.pictures()))
        try await fixture.open().stop()
        await DesktopStreams.untilIdle()
        let late = fixture.library.termination
        let stream = try await fixture.open()
        late(-100)
        fixture.library.end(0)
        await DesktopStreams.untilIdle()
        #expect(fixture.ended == [.byHost])
        withExtendedLifetime(stream) {}
    }

    @Test func takesSoundOnlyIfItWasAskedFor() async throws {
        let library = ScriptedLibrary(.connects, pictures: try Self.pictures())
        let fixture = try await Fixture(library)
        let silent = try await fixture.open(playsSound: false)
        #expect(silent.sound == nil && library.sound.decodeAndPlaySample == nil)
        silent.stop()

        let stream = try await fixture.open()
        let sound = try #require(stream.sound)
        var configuration = SoundTests.stereo
        #expect(library.sound.`init`(0, &configuration, nil, 0) == 0)
        sound.open()
        // Opus fills in for packets that never came.
        for _ in 0..<4 { library.sound.decodeAndPlaySample(nil, 0) }
        #expect(sound.read(480).count == 480)
        stream.stop()
        await DesktopStreams.untilIdle()
        #expect(!sound.start(), "It has ended")
        library.sound.decodeAndPlaySample(nil, 0)
        library.sound.cleanup()
    }

    @Test func letsGoOfKeysBeforeItStops() async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: Self.pictures()))
        let stream = try await fixture.open()
        stream.send(.key(usage: 0xE1, pressed: true, .shift))
        stream.send(.button(.left, pressed: true))
        await fixture.library.until("input", count: 2)
        stream.stop()
        await DesktopStreams.untilIdle()
        #expect(fixture.library.history == ["start", "input", "input", "input", "input", "stop"])
        #expect(fixture.library.input.suffix(2) == [.button(.left, pressed: false), .key(.shift, pressed: false, [])])
        stream.send(.move(right: 1, down: 1))
    }

    /// Nothing gets through, and the desktop still ends.
    @Test(arguments: [true, false])
    func endsWithAKeyItCannotLetGoOf(isLost: Bool) async throws {
        let fixture = try await Fixture(ScriptedLibrary(.connects, pictures: Self.pictures()))
        let stream = try await fixture.open()
        stream.send(.key(usage: 0x04, pressed: true, []))
        await fixture.library.until("input")
        fixture.library.fillUp()
        stream.send(.key(usage: 0x04, pressed: false, []))
        if isLost { fixture.library.end(-100) } else { stream.stop() }
        let clock = ContinuousClock()
        let took = await clock.measure { await DesktopStreams.untilIdle() }
        #expect(took < .seconds(2) && fixture.library.history.last == "stop")
        try await fixture.open().stop()
        await DesktopStreams.untilIdle()
    }

    // The library itself, as far as it goes without a real host.

    @Test func theLibrarySaysWhenTheStreamIsRefused() async throws {
        let rtsp = try StandInRTSP()
        let fixture = try await Fixture(ScriptedLibrary(.connects), driver: .library) { [port = rtsp.port] in
            $0.launchReply = "<gamesession>1</gamesession><sessionUrl0>rtsp://127.0.0.1:\(port)</sessionUrl0>"
        }
        for _ in 0..<2 {
            await #expect(throws: DesktopError.didNotStart(.library(stage: STAGE_RTSP_HANDSHAKE, code: 503))) {
                try await fixture.open()
            }
        }
        await DesktopStreams.untilIdle()
        #expect(fixture.requests == ["TLS /launch", "TLS /cancel", "TLS /launch", "TLS /cancel"])
    }

    @Test func theLibraryStartsAndEndsNoConnection() {
        // Links the whole streaming path: ENet, nanors and Expat too.
        var stream = STREAM_CONFIGURATION()
        LiInitializeStreamConfiguration(&stream)
        #expect(stream.width == 0)
        LiStopConnection()
        #expect(String(cString: LiGetStageName(STAGE_RTSP_HANDSHAKE)) == "RTSP handshake")
    }
}
