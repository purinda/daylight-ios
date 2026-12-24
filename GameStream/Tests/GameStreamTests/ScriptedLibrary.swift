import Foundation
import GameStreamCore
@testable import GameStream

/// Stands in for the streaming library's connection. It keeps the callbacks
/// it was started with and calls them when told to, as the library would.
final class ScriptedLibrary: @unchecked Sendable {
    enum Start: Sendable {
        case connects
        case fails(stage: Int32, code: Int32)
        /// It goes on until it's interrupted.
        case blocks
        /// It connects even though it was interrupted meanwhile.
        case connectsLate
        /// It forgets an interrupt that comes before its first stage, and
        /// then blocks.
        case forgetsAnInterrupt
    }

    /// Who is told of each call, in order with the host's requests.
    typealias Note = @Sendable (String) -> Void

    private let condition = NSCondition()
    // These belong to `condition`.
    private var starts: [Start]
    private var interrupts = 0
    private var listener = CONNECTION_LISTENER_CALLBACKS()
    private var renderer = DECODER_RENDERER_CALLBACKS()
    private var audio = AUDIO_RENDERER_CALLBACKS()
    private var isStarting = false
    private var log: [String] = []
    private var sent: [InputEvent] = []
    private var isFull = false
    private var asked = STREAM_CONFIGURATION()
    private let pictures: [Data]
    private let format: Int32

    /// Each start does the next of `starts`, and the last from then on. One
    /// that connects shows `pictures` before it returns.
    init(_ starts: Start..., pictures: [Data] = [], format: Int32 = VIDEO_FORMAT_H264) {
        self.starts = starts
        self.pictures = pictures
        self.format = format
    }

    var history: [String] { condition.withLock { log } }
    /// What the client sent the computer.
    var input: [InputEvent] { condition.withLock { sent } }
    /// Has it take no more input, as when nothing gets through.
    func fillUp() { condition.withLock { isFull = true } }
    /// What the client does with sound, if anything.
    var sound: AUDIO_RENDERER_CALLBACKS { condition.withLock { audio } }
    var configuration: STREAM_CONFIGURATION { condition.withLock { asked } }

    var driver: CoreDriver {
        CoreDriver(start: { _, configuration, listener, renderer, audio in
            self.condition.withLock { self.audio = audio!.pointee }
            return self.start(configuration!.pointee, listener!.pointee, renderer!.pointee)
        }, interrupt: {
            self.condition.withLock {
                self.interrupts += 1
                self.condition.broadcast()
            }
        }, stop: { self.note("stop") }, send: { event in
            self.condition.withLock {
                guard !self.isFull else { return .full }
                self.sent.append(event)
                self.log.append("input")
                return .taken
            }
        })
    }

    private func note(_ text: String) {
        condition.withLock {
            log.append(text)
            condition.broadcast()
        }
    }

    private func start(_ configuration: STREAM_CONFIGURATION, _ listener: CONNECTION_LISTENER_CALLBACKS,
                       _ renderer: DECODER_RENDERER_CALLBACKS) -> Int32 {
        let script = condition.withLock { () -> Start in
            log.append("start")
            asked = configuration
            (self.listener, self.renderer) = (listener, renderer)
            // The library forgets an interrupt that came before this.
            interrupts = 0
            isStarting = true
            condition.broadcast()
            return starts.count > 1 ? starts.removeFirst() : starts[0]
        }
        defer { condition.withLock { isStarting = false } }
        if case .forgetsAnInterrupt = script {
            condition.withLock {
                while interrupts == 0 { condition.wait() }
                interrupts = 0
            }
        }
        listener.stageStarting(STAGE_PLATFORM_INIT)
        switch script {
        case .fails(let stage, let code):
            listener.stageStarting(stage)
            return code
        case .blocks, .connectsLate:
            condition.withLock { while interrupts == 0 { condition.wait() } }
            if case .blocks = script { return -1 }
        case .forgetsAnInterrupt:
            let isInterrupted = condition.withLock { interrupts > 0 }
            if !isInterrupted { note("never interrupted") }
            return -1
        case .connects:
            break
        }
        guard renderer.setup(format, 0, 0, 0, nil, 0) == 0 else { return -2 }
        for picture in pictures { _ = submit(picture) }
        return 0
    }

    /// Hands over a picture in two parts, as the library does.
    func submit(_ picture: Data) -> Int32 {
        let submit = condition.withLock { renderer.submitDecodeUnit! }
        var bytes = [UInt8](picture).map { CChar(bitPattern: $0) }
        let half = bytes.count / 2
        return bytes.withUnsafeMutableBufferPointer { buffer in
            var last = LENTRY()
            (last.data, last.length) = (buffer.baseAddress! + half, Int32(buffer.count - half))
            return withUnsafeMutablePointer(to: &last) { last in
                var first = LENTRY()
                (first.next, first.data, first.length) = (last, buffer.baseAddress!, Int32(half))
                return withUnsafeMutablePointer(to: &first) { first in
                    var unit = DECODE_UNIT()
                    (unit.fullLength, unit.bufferList) = (Int32(buffer.count), first)
                    return submit(&unit)
                }
            }
        }
    }

    typealias Termination = @convention(c) (Int32) -> Void
    /// Where the newest connection takes word that it ended.
    var termination: Termination { condition.withLock { listener.connectionTerminated! } }
    func end(_ code: Int32) { termination(code) }

    /// Returns once `text` was called `count` times.
    func until(_ text: String, count: Int = 1) async {
        while condition.withLock({ log.count { $0 == text } < count }) { try? await Task.sleep(for: .milliseconds(2)) }
    }
}

/// A host whose stream can't be set up: it answers the first request with
/// this and closes the connection.
final class StandInRTSP: @unchecked Sendable {
    private let descriptor: Int32
    let port: UInt16

    init(answer: String = "RTSP/1.0 503 Service Unavailable\r\nCSeq: 1\r\n\r\n") throws {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let isListening = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 && listen(descriptor, 4) == 0 && getsockname(descriptor, $0, &length) == 0
            }
        }
        guard isListening else {
            close(descriptor)
            throw FixtureError.server
        }
        self.descriptor = descriptor
        port = UInt16(bigEndian: address.sin_port)
        Thread.detachNewThread {
            while true {
                let client = accept(descriptor, nil, nil)
                guard client >= 0 else { return }
                var request = [UInt8](repeating: 0, count: 4096)
                _ = recv(client, &request, request.count, 0)
                _ = answer.withCString { send(client, $0, strlen($0), 0) }
                shutdown(client, SHUT_RDWR)
                close(client)
            }
        }
    }

    deinit {
        shutdown(descriptor, SHUT_RDWR)
        close(descriptor)
    }
}
