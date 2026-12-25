import Foundation
import GameStreamCore
import Testing
@testable import GameStream

struct SoundTests {
    /// 5 ms of a sawtooth, encoded with libopus 1.6.1 at 64 kbps.
    private static let packet: [UInt8] = [
        0xEC, 0x9F, 0xE9, 0x16, 0x92, 0xD1, 0x39, 0x94, 0xA3, 0x25, 0xC5, 0x00, 0xF1, 0x62, 0xDF, 0xA9, 0x0E, 0xD1, 0xE2, 0xFA,
        0x0C, 0x02, 0x31, 0x8F, 0xA2, 0x44, 0x1E, 0x73, 0x8D, 0xE7, 0xB0, 0x93, 0x81, 0x59, 0x21, 0xFB, 0xDC, 0x0F, 0x10, 0xB1,
    ]

    static var stereo: OPUS_MULTISTREAM_CONFIGURATION {
        OPUS_MULTISTREAM_CONFIGURATION(sampleRate: 48_000, channelCount: 2, streams: 1, coupledStreams: 1,
                                       samplesPerFrame: 240, mapping: (0, 1, 0, 0, 0, 0, 0, 0))
    }

    private static func sound(_ configuration: OPUS_MULTISTREAM_CONFIGURATION = stereo) throws -> StreamSound {
        let sound = try #require(StreamSound())
        sound.setUp(configuration)
        sound.open()
        return sound
    }

    private static func send(_ packets: Int, to sound: StreamSound, _ bytes: [UInt8] = packet) {
        for _ in 0..<packets {
            bytes.map { CChar(bitPattern: $0) }.withUnsafeBufferPointer { sound.take($0.baseAddress, length: Int32($0.count)) }
        }
    }

    /// Whatever a device asks for at a time.
    @Test(arguments: [256, 480, 1024, 4096])
    func beginsAMomentBehindAndThenFlows(frames: Int) throws {
        let sound = try Self.sound()
        // One packet short of the lead, up to half of what it holds.
        let needed = min(frames + 480, 4096)
        let packets = (needed + 239) / 240
        Self.send(packets - 1, to: sound)
        let early = sound.read(frames)
        #expect(early.count == 0 && early.samples.allSatisfy { $0 == 0 })
        Self.send(1, to: sound)
        let first = sound.read(frames)
        #expect(first.count == frames && first.samples.contains { $0 != 0 })
        // It runs out, and waits for the lead again.
        while sound.read(frames).count == frames {}
        Self.send(1, to: sound)
        #expect(sound.read(frames).count == 0)
    }

    @Test func goesRoundWithoutAGap() throws {
        let sound = try Self.sound()
        Self.send(4, to: sound)
        for _ in 0..<200 {
            #expect(sound.read(480).count == 480)
            Self.send(2, to: sound)
        }
    }

    @Test func catchesUpWithThePicture() throws {
        let sound = try Self.sound()
        // Far more than it holds, so the last are dropped.
        Self.send(100, to: sound)
        #expect(sound.read(480).count == 480)
        #expect(sound.read(480).count == 480)
        #expect(sound.read(480).count == 0)
    }

    @Test func fillsInForLostAndDamagedPackets() throws {
        let sound = try Self.sound()
        Self.send(2, to: sound)
        sound.take(nil, length: 0)
        Self.send(1, to: sound, [0xFF, 0xFF, 0xFF])
        #expect(sound.read(480).count == 480)
    }

    @Test func dropsWhatComesWhileItIsStopped() throws {
        let sound = try Self.sound()
        Self.send(8, to: sound)
        sound.stop()
        Self.send(8, to: sound)
        sound.open()
        #expect(sound.read(480).count == 0)
        Self.send(4, to: sound)
        #expect(sound.read(480).count == 480)
    }

    @Test func staysSilentForSoundInAnotherForm() throws {
        var surround = Self.stereo
        (surround.channelCount, surround.streams, surround.coupledStreams) = (6, 4, 2)
        var short = Self.stereo
        short.samplesPerFrame = 0
        for configuration in [surround, short] {
            let sound = try Self.sound(configuration)
            Self.send(8, to: sound)
            #expect(sound.read(480).count == 0)
        }
    }

    @Test func neverPlaysOnceEnded() throws {
        let sound = try Self.sound()
        sound.end()
        #expect(!sound.start())
        // The in-memory reader used by LAN tests cannot reopen it either.
        sound.open()
        Self.send(8, to: sound)
        #expect(sound.read(480).count == 0)
        sound.stop()
        sound.end()
    }

    @Test func writesAndReadsAtTheSameTime() async throws {
        let sound = try Self.sound()
        async let writing: Void = Task.detached { Self.send(4000, to: sound) }.value
        let read = await Task.detached { (0..<4000).reduce(0) { sum, _ in sum + sound.read(240).count } }.value
        await writing
        #expect(read <= 4000 * 240)
    }
}
