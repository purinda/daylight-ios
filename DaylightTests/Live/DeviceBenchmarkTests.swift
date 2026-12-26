#if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
import CoreMedia
import DaylightDirect
import Foundation
import Testing
@testable import Daylight

@MainActor
struct DeviceBenchmarkTests {
    private let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)

    private struct Result: Decodable {
        let attemptID: UUID
        let path, outcome: String
        let network, reason: String?
        let submitted, decoded, replaced: Int
        let durationMs, longestGapMs: Double
        let reference: Reference?
        struct Reference: Decodable { let ids, ticks: [Int] }
    }

    private func read(_ id: UUID) throws -> Result {
        let bytes = try Data(contentsOf: directory.appending(component: id.uuidString + ".json"))
        let text = String(decoding: bytes, as: UTF8.self)
        #expect(!text.contains(SampleMacs.studio.name))
        #expect(!text.contains(SampleMacs.studioID.rawValue))
        let result = try JSONDecoder().decode(Result.self, from: bytes)
        #expect(result.attemptID == id)
        return result
    }

    @Test func forcesOnlyTheOptedInDirectLaunchAndRestoresNormalRequests() async throws {
        let rig = ConnectionRig(playsSound: false)
        let trace = ConnectionTrace(observePath: false) { _ in }
        trace.benchmark = DeviceBenchmark(directory: directory)
        let id = trace.begin()
        let picture = PictureSettings(resolution: .qhd, bitrate: .manual(mbps: 30))
        let session = try await trace.duringAttempt(id) { try await rig.connect(picture: picture) }
        session.disconnect()
        let request = try #require(rig.dialer.calls.first?.request)
        #expect(request.width == 1920 && request.height == 1080 && request.frameRate == 60)
        #expect(request.startBitrate == 5000 && request.maximumBitrate == 5000)
        #expect(request.allowsHEVC && request.audio && request.sharing.isEmpty)
        #expect(DeviceBenchmark.active == nil)
        let ordinary = try await rig.connect(picture: picture)
        ordinary.disconnect()
        let normal = try #require(rig.dialer.calls.last?.request)
        #expect(normal.width == 2560 && normal.maximumBitrate == 30000 && normal.sharing == .all)
        #expect(!normal.audio)
    }

    @Test func localTestKeepsSettingsBlocksInputAndAllowsEarlyExit() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let saved = PictureSettings(resolution: .uhd, bitrate: .manual(mbps: 40))
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio],
                              pictureSettings: [SampleMacs.studioID: saved])
        let app = harness.model
        app.trace.benchmark = DeviceBenchmark(directory: directory)
        app.becameActive()
        app.connect(to: SampleMacs.studioID)
        await app.connectTask?.value
        let id = try #require(app.trace.id)
        let session = try #require(harness.connections.session)
        #expect(try read(id).outcome == "interrupted")
        #expect(harness.connections.pictures == [DeviceBenchmark.picture])
        #expect(app.sharing == nil && app.displays == nil)
        app.send(.text("unused"))
        app.send(.move(right: 1, down: 0))
        #expect(session.inputs.isEmpty && session.pointerInputs.isEmpty)
        app.disconnect()
        #expect(!session.isOpen && app.connection == .idle && app.alert == nil)
        #expect(app.pictureSettings(for: SampleMacs.studioID) == saved)
        #expect(harness.preferences.pictureSettings[SampleMacs.studioID] == saved)
        let result = try read(id)
        #expect(result.outcome == "stopped" && result.path == "lan")
        #expect(result.submitted == 0 && result.durationMs == result.longestGapMs)
    }

    @Test func lostInternetThenBackgroundedRetryHaveSeparateReportsAndAlerts() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let harness = Harness(pairs: [SampleMacs.pairedStudio], signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(SampleMacs.studio)]))
        let app = harness.model
        app.trace.benchmark = DeviceBenchmark(directory: directory)
        app.becameActive()
        app.connect(to: SampleMacs.studioID)
        app.trace.record(.cellular)
        await app.connectTask?.value
        let first = try #require(app.trace.id)
        harness.connections.session?.end(.lost)
        #expect(app.alert?.retry == .reconnect)
        app.retryAfterAlert()
        await app.connectTask?.value
        let next = try #require(app.trace.id)
        app.trace.record(.lateEnding, for: first)
        app.movedToBackground()
        #expect(app.alert?.reason == .ended(.background))
        let lost = try read(first)
        #expect(lost.outcome == "disconnected" && lost.reason == "ended.lost")
        #expect(lost.network == "cellular" && lost.path == "internet")
        #expect(try read(next).outcome == "background")
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 2)
    }

    @Test func declinesSunshineBeforeDiallingAndRecordsFailure() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let harness = Harness(nearby: .found([SampleMacs.linux]), pairs: [SampleMacs.pairedLinux])
        let app = harness.model
        app.trace.benchmark = DeviceBenchmark(directory: directory)
        app.becameActive()
        app.connect(to: SampleMacs.linuxID)
        let result = try read(#require(app.trace.id))
        #expect(harness.connections.routes.isEmpty && app.alert?.reason == .failed(.incompatible))
        #expect(result.outcome == "failed" && result.reference == nil)
    }

    @Test func timerStartsAtConnectionAndReturnsToMacsWithoutAnAlert() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        let app = harness.model
        var events: [ConnectionEvent.Kind] = []
        app.trace = ConnectionTrace(observePath: false) { events.append($0.kind) }
        app.trace.benchmark = DeviceBenchmark(directory: directory, duration: .milliseconds(30)) { [weak app] in
            app?.benchmarkExpired()
        }
        app.becameActive()
        app.connect(to: SampleMacs.studioID)
        let id = try #require(app.trace.id)
        await app.connectTask?.value
        try await until { app.connection == .idle }
        #expect(harness.connections.session?.isOpen == false && app.alert == nil)
        #expect(events == [.attempt, .local, .connected, .benchmarkStop])
        let result = try read(id)
        #expect(result.outcome == "shortRun" && result.durationMs >= 30)
    }

    private final class Sink: PictureRendering {
        let mustBeFlushed = false
        let isReadyForMoreMediaData = true
        func enqueue(_ sample: CMSampleBuffer) {}
        func flush(removingPicture: Bool) {}
    }

    @Test func attachesBeforeFirstRefreshAndRejectsStaleRenderer() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = DeviceBenchmark(directory: directory)
        let trace = ConnectionTrace(observePath: false) { _ in }
        trace.benchmark = recorder
        let id = trace.begin()
        trace.dialing(.local(SampleMacs.studio))
        trace.record(.connected)
        let pacer = PicturePacer(feed: PictureFeed(renderer: Sink()))
        recorder.attach(pacer, attemptID: id)
        recorder.attach(PicturePacer(feed: PictureFeed(renderer: Sink())), attemptID: UUID())
        let pictures = StandInPictures()
        let pixels = try madeUpPicture(width: 128, height: 72)
        pictures.send(pixels)
        pacer.start(pictures)
        pictures.send(pixels)
        pictures.send(pixels)
        pacer.refresh()
        trace.record(.toolbarStop)
        let result = try read(id)
        #expect(result.submitted == 2 && result.decoded == 3 && result.replaced == 1)
        #expect(result.reference?.ids == [-1, -1] && result.reference?.ticks == [-1, -1])
    }
}
#endif
