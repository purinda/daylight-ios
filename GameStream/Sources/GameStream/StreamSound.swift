import CGameStream
import Foundation
import GameStreamCore

/// A desktop's sound. Nothing plays until `start`, and what the computer
/// sent before that is dropped.
///
/// It leaves the app's audio session alone, which has to be active first.
public final class StreamSound: @unchecked Sendable {
    // One lock around starting and stopping, since the app does both and
    // the desktop stops it when it ends. The threads that decode and play
    // never take it.
    private let lock = NSLock()
    private let sound: OpaquePointer
    private var isEnded = false

    // These belong to whoever decodes: the library, on one thread at a
    // time.
    private var decoder: OpaquePointer?
    private var samples: [Int16] = []

    init?() {
        guard let sound = GSSoundCreate() else { return nil }
        self.sound = sound
    }

    deinit {
        cleanUp()
        GSSoundDestroy(sound)
    }

    /// Plays from now on, afresh if it already did. False if it can't, or
    /// once the desktop has ended.
    public func start() -> Bool {
        lock.withLock { !isEnded && GSSoundStart(sound) }
    }

    /// Stops playing, until the next `start`.
    public func stop() {
        lock.withLock { GSSoundStop(sound) }
    }

    /// Stops for good.
    func end() {
        lock.withLock {
            isEnded = true
            GSSoundStop(sound)
        }
    }

    // What the library calls.

    /// Gets ready for the packets `configuration` describes. A desktop with
    /// sound in another form stays silent.
    func setUp(_ configuration: OPUS_MULTISTREAM_CONFIGURATION) {
        cleanUp()
        guard configuration.sampleRate == 48_000, configuration.channelCount == 2,
              configuration.streams == 1, configuration.coupledStreams == 1,
              (120...2880).contains(configuration.samplesPerFrame) else { return }
        let mapping = [configuration.mapping.0, configuration.mapping.1]
        decoder = opus_multistream_decoder_create(48_000, 2, 1, 1, mapping, nil)
        samples = [Int16](repeating: 0, count: Int(configuration.samplesPerFrame) * 2)
    }

    /// Decodes one packet. Nil is one that was lost, which Opus fills in
    /// for, as it does for one that is damaged.
    func take(_ packet: UnsafePointer<CChar>?, length: Int32) {
        guard let decoder else { return }
        let size = Int32(samples.count / 2)
        var frames: Int32 = -1
        if let packet, length > 0 {
            frames = packet.withMemoryRebound(to: UInt8.self, capacity: Int(length)) {
                opus_multistream_decode(decoder, $0, length, &samples, size, 0)
            }
        }
        if frames < 0 { frames = opus_multistream_decode(decoder, nil, 0, &samples, size, 0) }
        if frames > 0 { GSSoundWrite(sound, samples, UInt32(frames)) }
    }

    func cleanUp() {
        if let decoder { opus_multistream_decoder_destroy(decoder) }
        decoder = nil
    }

    // Tests can read the ring instead of starting an audio unit. A real
    // host can end the session and reset the reader during either call.
    func open() {
        lock.withLock {
            if !isEnded { GSSoundSetOpen(sound, true) }
        }
    }

    func read(_ frames: Int) -> (count: Int, samples: [Int16]) {
        var samples = [Int16](repeating: 1, count: frames * 2)
        let count = lock.withLock { GSSoundRead(sound, &samples, UInt32(frames)) }
        return (Int(count), samples)
    }
}
