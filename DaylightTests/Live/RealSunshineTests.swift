#if targetEnvironment(simulator)
import CoreVideo
import DaylightIdentity
import DaylightMedia
import DaylightPairing
import Foundation
import os
import Testing
@testable import GameStream
@testable import Daylight

/// Opt-in, real LAN test. The simulator keeps its own pairing across runs,
/// separate from the app's. No desktop contents or keys go in the report.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(7)))
struct RealSunshineTests {
    private nonisolated static let environment = ProcessInfo.processInfo.environment
    private nonisolated static let host = environment["DAYLIGHT_SUNSHINE_HOST"]
    private let client = GameStreamClient(deviceName: "Daylight iOS Test")
    private let storage = DeviceKeychainStorage(service: SunshineStore.appService + ".integration")

    @Test(.enabled(if: host != nil, "Set DAYLIGHT_SUNSHINE_HOST to test an actual Sunshine computer"))
    func checksSunshineOnTheLAN() async throws {
        let host = try #require(Self.host)
        let port = GameStreamClient.port
        let info = try await client.info(host: host, port: port)
        try #require(!info.isDaylight)
        let store = try SunshineStore(storage: storage)
        let checks = HostChecks(macs: PairedHostCheck(identity: try DeviceIdentity.generate()),
                                sunshine: client, pairings: store)
        // With no saved addresses, a result must have come from Bonjour.
        let unpaired = LiveDiscoveryService(checks: checks, store: StandInPairings([]))
        if Self.environment["DAYLIGHT_SUNSHINE_PROBE"] == "bonjour" {
            var found: NearbyMac?
            unpaired.start { update in
                if case .found(let computers) = update {
                    found = computers.first { $0.id.hostID == info.id }
                }
            }
            defer { unpaired.stop() }
            try await until { found != nil }
            #expect(found?.kind == .sunshine && found?.isPaired == false)
            return
        }
        let entered = try await unpaired.find(at: host)
        try #require(entered.kind == .sunshine && !entered.isPaired && entered.id.hostID == info.id)
        if Self.environment["DAYLIGHT_SUNSHINE_PROBE"] == "probe" { return }
        if Self.environment["DAYLIGHT_SUNSHINE_PROBE"] == "expire" {
            // A new identity for this attempt only. Never print the PIN
            // or replace the simulator's saved pairing.
            let pin = try PairingPIN.random()
            let start = ContinuousClock.now
            do {
                _ = try await client.pair(with: info.id, host: host, port: port, pin: pin.digits)
                Issue.record("An unanswered request unexpectedly paired")
            } catch {
                #expect(error == .pinExpired)
            }
            #expect(start.duration(to: .now) >= GameStreamClient.pinTime)
            let after = try await client.info(host: host, port: port)
            #expect(after.id == info.id)
            return
        }

        let verified = try await verifyPairing(on: host, id: info.id, store: store)
        let pairings = DevicePairings(macs: StandInPairings([]), sunshine: store)
        let found = try await LiveDiscoveryService(checks: checks, store: pairings).find(at: host)
        try #require(found.isPaired && found.kind == .sunshine && found.id == entered.id)

        guard let choice = Self.environment["DAYLIGHT_SUNSHINE_STREAM"] else { return }
        let resolution = try #require(Resolution(rawValue: choice))
        try store.save(verified)
        do {
            try await stream(verified, resolution: resolution)
            await DesktopStreams.untilIdle()
            try await reconnect(found, resolution: resolution, store: store)
        } catch {
            await DesktopStreams.untilIdle()
            throw error
        }
    }

    private func verifyPairing(on host: String, id: UUID, store: SunshineStore) async throws -> PairedComputer {
        let port = GameStreamClient.port
        if !store.computers.contains(where: { $0.id == id }) {
            let directory = try #require(Self.environment["DAYLIGHT_SUNSHINE_PAIR_DIR"],
                                         "Run the pairing step first")
            let pin = try PairingPIN.random()
            let file = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent("pin")
            // Only the local operator sees the PIN. Keep it out of XCTest logs.
            try Data(pin.digits.utf8).write(to: file, options: .withoutOverwriting)
            defer { try? FileManager.default.removeItem(at: file) }
            let computer = try await client.pair(with: id, host: host, port: port, pin: pin.digits)
            try store.save(computer)
        }
        let saved = try SunshineStore(storage: storage)
        let paired = try #require(saved.computers.first { $0.id == id })
        let verified = try await client.check(paired, host: host, port: port)
        #expect(verified.pairingID == paired.pairingID)
        #expect(verified.lastIPv4 != nil)
        return verified
    }

    /// Use the app's connection service with sound off for the second pass.
    private func reconnect(_ found: NearbyMac, resolution: Resolution, store: SunshineStore) async throws {
        let output = StandInOutput()
        let sound = DesktopSound(output: output, center: NotificationCenter())
        let desktops = SunshineDesktops(streams: DesktopStreams(client: client))
        let service = SunshineConnectionService(store: store, desktops: desktops, sound: sound, playsSound: { false })
        let ends = Reports<SessionEnd>()
        let session = try await service.connect(.local(found), picture: PictureSettings(resolution: resolution),
                                                ended: ends.report)
        do {
            defer { session.disconnect() }
            let pictures = try #require(session.pictures)
            let count = OSAllocatedUnfairLock(initialState: 0)
            pictures.show { _ in count.withLock { $0 += 1 } }
            defer { pictures.show(nil) }
            try await until { count.withLock { $0 >= 3 } }
            #expect(session.pictureSize == CGSize(width: resolution.width, height: resolution.height))
            if Self.environment["DAYLIGHT_SUNSHINE_INPUT"] == "1" {
                // No clicks or typing. Use only with a dedicated input target.
                session.send(.place(x: 0.5, y: 0.5))
                try await Task.sleep(for: .milliseconds(300))
                session.send(.move(right: 12, down: 7))
                try await Task.sleep(for: .milliseconds(300))
                session.send(.hardwareKey(usage: 0xE1, pressed: true, modifiers: [.shift]))
                session.send(.hardwareKey(usage: 0xE1, pressed: false, modifiers: []))
                try await Task.sleep(for: .milliseconds(300))
            }
        }
        await DesktopStreams.untilIdle()
        await sound.untilIdle()
        #expect(ends.count == 0 && output.log.isEmpty)
    }

    /// Read decoded stereo frames in memory, never through the simulator's
    /// speaker. The host may be silent. Keep counts only.
    private func stream(_ computer: PairedComputer, resolution: Resolution) async throws {
        let picture = PictureSettings(resolution: resolution)
        let request = DesktopRequest(width: resolution.width, height: resolution.height,
                                     frameRate: PictureSettings.frameRate, kilobits: picture.kilobits,
                                     allowsHEVC: HardwareDecoding.supports(.hevc), playsSound: true)
        let ended = OSAllocatedUnfairLock(initialState: false)
        let opening = Task {
            try await DesktopStreams(client: client).open(computer, request) { _ in
                ended.withLock { $0 = true }
            }
        }
        let deadline = Task {
            try await Task.sleep(for: SunshineConnectionService.deadline)
            opening.cancel()
        }
        defer { deadline.cancel() }
        let desktop = try await withTaskCancellationHandler {
            try await opening.value
        } onCancel: {
            opening.cancel()
        }
        defer { desktop.stop() }
        let size = CGSize(width: resolution.width, height: resolution.height)
        #expect(desktop.pictureSize == size)
        let frames = OSAllocatedUnfairLock(initialState: 0)
        desktop.pictures.show { pixels in
            if CVPixelBufferGetWidth(pixels) == resolution.width && CVPixelBufferGetHeight(pixels) == resolution.height {
                frames.withLock { $0 += 1 }
            }
        }
        defer { desktop.pictures.show(nil) }
        let audio = try #require(desktop.sound)
        audio.open()
        var stereoFrames = 0
        var hasSignal = false
        let end = ContinuousClock.now + .seconds(4)
        while ContinuousClock.now < end && !ended.withLock({ $0 }) {
            let audioBlock = audio.read(480)
            stereoFrames += audioBlock.count
            if !hasSignal {
                hasSignal = audioBlock.samples.prefix(2 * audioBlock.count).contains { $0 != 0 }
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        let pictures = frames.withLock { $0 }
        print("Sunshine \(resolution.rawValue) in 4 seconds, \(pictures) pictures and " +
              "\(stereoFrames) stereo frames, signal \(hasSignal)")
        #expect(pictures >= 3)
        // Still request sound from the client. A host configured with
        // stream_audio=disabled should send no audio, even on request.
        let expectation = Self.environment["DAYLIGHT_SUNSHINE_AUDIO"]
        if expectation == "--host-audio-disabled" {
            #expect(stereoFrames == 0)
        } else {
            #expect(stereoFrames >= 48_000)
            if expectation == "--expect-audio-signal" { #expect(hasSignal) }
        }
        #expect(!ended.withLock { $0 })
    }
}
#endif
