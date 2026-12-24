import CGameStream
import CoreMedia
import Foundation
import GameStreamCore

/// The streaming library's calls, which tests replace.
struct CoreDriver: Sendable {
    typealias Start = @Sendable (PSERVER_INFORMATION?, PSTREAM_CONFIGURATION?, PCONNECTION_LISTENER_CALLBACKS?,
                                 PDECODER_RENDERER_CALLBACKS?, PAUDIO_RENDERER_CALLBACKS?) -> Int32
    var start: Start
    var interrupt: @Sendable () -> Void
    var stop: @Sendable () -> Void
    var send: @Sendable (InputEvent) -> InputEvent.Outcome

    static let library: CoreDriver = {
        GSDiscardLogs()
        return CoreDriver(start: { LiStartConnection($0, $1, $2, $3, $4, nil, 0, nil, 0) },
                          interrupt: { LiInterruptConnection() }, stop: { LiStopConnection() },
                          send: { $0.send() })
    }()
}

/// One connection of the streaming library, used once.
///
/// The library has one connection for the whole process, and its callbacks
/// don't say which it is. So only one of these may be past `start` until
/// its `stop` has returned, which `DesktopLife` sees to. Both block, and
/// run on one thread at a time. `interrupt` may be called on any.
final class CoreConnection: @unchecked Sendable {
    // Never held across start, stop, or a call to `video` or `ended`.
    private static let lock = NSLock()
    nonisolated(unsafe) private static var active: CoreConnection?
    /// The library reports an ending on a thread that can outlast `stop`.
    /// Each connection has another entry point than the one before, so that
    /// a late report can't end the next.
    nonisolated(unsafe) private static var usesSecondEntry = false

    private enum Phase { case idle, starting, running, stopping, finished }

    private let driver: CoreDriver
    private let video: VideoDecoder
    private let sound: StreamSound?
    private let ended: @Sendable (Int32) -> Void
    private var phase = Phase.idle
    private var isCancelled = false
    private var stage = STAGE_NONE
    private var codec: CMVideoCodecType?
    private var offersHEVC = false
    private var hasEnded = false

    /// Calls `ended` at most once, with the library's code, if the
    /// connection ends other than by `stop`. That can be before `start` has
    /// returned. Without `sound` nothing is done with the computer's.
    init(driver: CoreDriver, video: VideoDecoder, sound: StreamSound?, ended: @escaping @Sendable (Int32) -> Void) {
        self.driver = driver
        self.video = video
        self.sound = sound
        self.ended = ended
    }

    /// Connects to the desktop that `launch` started. If it throws, nothing
    /// is left to stop.
    func start(_ launch: DesktopLaunch) throws(DesktopError) {
        let texts = [launch.address, launch.protocolVersion, launch.gfeVersion, launch.sessionURL]
        guard !texts.contains(where: { $0?.utf8.contains(0) == true }) else { throw .didNotStart(.invalidReply) }
        // The other flags for HEVC don't say that it can send plain HEVC.
        let hevc = launch.request.allowsHEVC && launch.codecs & UInt32(SCM_HEVC) != 0
        var listener = CONNECTION_LISTENER_CALLBACKS()
        LiInitializeConnectionCallbacks(&listener)
        listener.stageStarting = { CoreConnection.starting(stage: $0) }
        let isFree = Self.lock.withLock {
            guard !isCancelled, phase == .idle, Self.active == nil else { return false }
            Self.active = self
            phase = .starting
            offersHEVC = hevc
            Self.usesSecondEntry.toggle()
            if Self.usesSecondEntry {
                listener.connectionTerminated = { CoreConnection.terminated($0, atSecondEntry: true) }
            } else {
                listener.connectionTerminated = { CoreConnection.terminated($0, atSecondEntry: false) }
            }
            return true
        }
        guard isFree else { throw .host(.cancelled) }

        var renderer = DECODER_RENDERER_CALLBACKS()
        LiInitializeVideoCallbacks(&renderer)
        renderer.setup = { format, _, _, _, _, _ in CoreConnection.setUpVideo(format) }
        // It comes on the library's own thread for decoding, behind a queue,
        // so that a slow picture doesn't hold up the network.
        renderer.submitDecodeUnit = { CoreConnection.take($0) }
        var audio = AUDIO_RENDERER_CALLBACKS()
        LiInitializeAudioCallbacks(&audio)
        if sound != nil {
            // Sound that can't play never keeps the desktop from opening.
            audio.`init` = { _, configuration, _, _ in
                if let configuration { CoreConnection.sound?.setUp(configuration.pointee) }
                return 0
            }
            audio.decodeAndPlaySample = { CoreConnection.sound?.take($0, length: $1) }
            audio.cleanup = { CoreConnection.sound?.cleanUp() }
        }

        var configuration = Self.configuration(launch, hevc: hevc)
        var server = SERVER_INFORMATION()
        LiInitializeServerInformation(&server)
        server.serverCodecModeSupport = Int32(bitPattern: launch.codecs)
        let code = launch.address.withCString { address in
            launch.protocolVersion.withCString { version in
                withOptionalCString(launch.gfeVersion) { gfe in
                    withOptionalCString(launch.sessionURL) { url in
                        server.address = address
                        server.serverInfoAppVersion = version
                        server.serverInfoGfeVersion = gfe
                        server.rtspSessionUrl = url
                        return driver.start(&server, &configuration, &listener, &renderer, &audio)
                    }
                }
            }
        }
        let (wasCancelled, stage) = Self.lock.withLock {
            // The library has already undone a start that failed.
            if code != 0 { finish() } else { phase = .running }
            return (isCancelled, self.stage)
        }
        if wasCancelled {
            stop()
            throw .host(.cancelled)
        }
        guard code == 0 else { throw .didNotStart(.library(stage: stage, code: code)) }
    }

    /// Has `start` give up soon, or not begin. It does nothing once
    /// connected.
    func interrupt() {
        Self.lock.withLock {
            guard phase == .idle || phase == .starting else { return }
            isCancelled = true
            if phase == .starting { driver.interrupt() }
        }
    }

    /// Ends the connection, once every thread of the library's has let go of
    /// it. It does nothing unless `start` connected.
    func stop() {
        let isRunning = Self.lock.withLock {
            guard phase == .running else { return false }
            phase = .stopping
            return true
        }
        guard isRunning else { return }
        driver.stop()
        Self.lock.withLock { finish() }
    }

    private func finish() {
        phase = .finished
        Self.active = nil
    }

    private static func starting(stage: Int32) {
        lock.withLock {
            guard let active else { return }
            active.stage = stage
            // The library forgets an interrupt that comes before its first
            // stage, so say it again.
            if active.isCancelled { active.driver.interrupt() }
        }
    }

    /// The computer chose this format, of those it was offered.
    private static func setUpVideo(_ format: Int32) -> Int32 {
        lock.withLock {
            guard let active, active.phase == .starting else { return -1 }
            switch format {
            case VIDEO_FORMAT_H264: active.codec = kCMVideoCodecType_H264
            case VIDEO_FORMAT_H265 where active.offersHEVC: active.codec = kCMVideoCodecType_HEVC
            default: return -1
            }
            return 0
        }
    }

    private static func take(_ unit: PDECODE_UNIT?) -> Int32 {
        let (video, codec) = lock.withLock { () -> (VideoDecoder?, CMVideoCodecType?) in
            guard let active, !active.isCancelled, active.phase == .starting || active.phase == .running else {
                return (nil, nil)
            }
            return (active.video, active.codec)
        }
        guard let video, let codec else { return DR_OK }
        guard let data = unit.flatMap({ copyPicture($0.pointee) }) else { return DR_NEED_IDR }
        return video.take(data, codec: codec) ? DR_OK : DR_NEED_IDR
    }

    /// The library uses it only while it has a connection.
    private static var sound: StreamSound? { lock.withLock { active?.sound } }

    private static func terminated(_ code: Int32, atSecondEntry second: Bool) {
        let ended = lock.withLock { () -> (@Sendable (Int32) -> Void)? in
            guard second == usesSecondEntry, let active, !active.hasEnded,
                  active.phase == .starting || active.phase == .running else { return nil }
            active.hasEnded = true
            return active.ended
        }
        ended?(code)
    }

    static func configuration(_ launch: DesktopLaunch, hevc: Bool) -> STREAM_CONFIGURATION {
        var configuration = STREAM_CONFIGURATION()
        LiInitializeStreamConfiguration(&configuration)
        configuration.width = Int32(launch.request.width)
        configuration.height = Int32(launch.request.height)
        configuration.fps = Int32(launch.request.frameRate)
        configuration.bitrate = Int32(launch.request.kilobits)
        configuration.clientRefreshRateX100 = configuration.fps * 100
        configuration.streamingRemotely = STREAM_CFG_AUTO
        configuration.packetSize = 1024
        // AUDIO_CONFIGURATION_STEREO, which Swift can't read: two channels,
        // left and right.
        configuration.audioConfiguration = 0x3 << 16 | 2 << 8 | 0xCA
        configuration.supportedVideoFormats = VIDEO_FORMAT_H264 | (hevc ? VIDEO_FORMAT_H265 : 0)
        configuration.colorSpace = COLORSPACE_REC_709
        configuration.colorRange = COLOR_RANGE_LIMITED
        configuration.encryptionFlags = Int32(bitPattern: ENCFLG_ALL)
        withUnsafeMutableBytes(of: &configuration.remoteInputAesKey) { $0.copyBytes(from: launch.key) }
        withUnsafeMutableBytes(of: &configuration.remoteInputAesIv) { $0.copyBytes(from: launch.iv) }
        return configuration
    }
}

private func withOptionalCString<T>(_ string: String?, _ body: (UnsafePointer<CChar>?) -> T) -> T {
    guard let string else { return body(nil) }
    return string.withCString { body($0) }
}

/// One picture, whole. The library frees its parts once it has been taken.
func copyPicture(_ unit: DECODE_UNIT) -> Data? {
    let count = Int(unit.fullLength)
    guard count > 0, count <= 32 * 1024 * 1024 else { return nil }
    var data = Data(count: count)
    let isWhole = data.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) -> Bool in
        var part = unit.bufferList
        var offset = 0
        while let piece = part?.pointee {
            let length = Int(piece.length)
            guard let bytes = piece.data, length > 0, length <= count - offset else { return false }
            buffer.baseAddress!.advanced(by: offset).copyMemory(from: bytes, byteCount: length)
            offset += length
            part = piece.next
        }
        return offset == count
    }
    return isWhole ? data : nil
}
