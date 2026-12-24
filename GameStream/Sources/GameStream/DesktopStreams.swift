import Foundation
import os

/// Why a desktop ended other than by `stop`.
public enum DesktopEnd: Equatable, Sendable {
    /// The computer ended it.
    case byHost
    /// The connection was lost.
    case lost
}

/// Opens the desktops of paired computers, one at a time.
public struct DesktopStreams: Sendable {
    private let client: GameStreamClient
    private let driver: CoreDriver

    public init(client: GameStreamClient) {
        self.init(client: client, driver: .library)
    }

    init(client: GameStreamClient, driver: CoreDriver) {
        self.client = client
        self.driver = driver
    }

    /// Opens the desktop of `computer`, and returns once its first picture
    /// has come.
    ///
    /// The desktop before must have ended first, which can take a while
    /// after a connection that was given up. `began` is called once this
    /// one's turn has come. `ended` is called at most once, if the desktop
    /// ends other than by `stop`. When the task is cancelled this returns
    /// at once, and what was begun is undone behind it.
    public func open(_ computer: PairedComputer, _ request: DesktopRequest,
                     began: @escaping @Sendable () -> Void = {},
                     ended: @escaping @Sendable (DesktopEnd) -> Void) async throws(DesktopError) -> DesktopStream {
        try await DesktopLife(client: client, driver: driver, computer: computer, request: request, ended: ended)
            .open(began: began)
    }

    /// Returns once every desktop opened so far has ended, and nothing of
    /// them runs any more.
    public static func untilIdle() async {
        await DesktopLife.newest.withLock { $0 }?.value
    }
}

/// A computer's desktop that is open. It ends when nobody holds it.
public final class DesktopStream: Sendable {
    /// The size of its pictures, in pixels.
    public let pictureSize: CGSize
    public let pictures: StreamPictures
    /// Its sound, if any was asked for.
    public let sound: StreamSound?
    private let life: DesktopLife

    fileprivate init(size: CGSize, life: DesktopLife) {
        pictureSize = size
        pictures = life.pictures
        sound = life.sound
        self.life = life
    }

    deinit { life.stop() }

    /// Does this on the computer, in the order it's given.
    public func send(_ input: DesktopInput) { life.input.send(input) }

    /// Ends the desktop, behind the caller. A call to `ended` that has
    /// begun may still finish, but none begins after this.
    public func stop() { life.stop() }
}

/// All there is of one desktop, from asking the computer for it until
/// nothing of it runs any more. It never holds its `DesktopStream`.
private final class DesktopLife: Sendable {
    /// The task of the newest life. Each waits for the one before.
    static let newest = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)
    /// Where the library starts and stops, which block.
    private static let worker = DispatchQueue(label: "org.nerdstorm.daylight.ios.desktop", qos: .userInitiated)

    private enum Event: Sendable {
        case picture(CGSize)
        case ended(Int32)
        case stop
    }

    private struct State {
        var isStopped = false
        var launching: Task<Result<DesktopLaunch, DesktopError>, Never>?
        var ended: (@Sendable (DesktopEnd) -> Void)?
    }

    let pictures = StreamPictures()
    let sound: StreamSound?
    let input: InputSender
    private let client: GameStreamClient
    private let computer: PairedComputer
    private let request: DesktopRequest
    private let core: CoreConnection
    private let video: VideoDecoder
    private let events: AsyncStream<Event>
    private let sendEvent: AsyncStream<Event>.Continuation
    private let answer = Answer<Result<DesktopStream, DesktopError>>()
    private let state: OSAllocatedUnfairLock<State>

    init(client: GameStreamClient, driver: CoreDriver, computer: PairedComputer, request: DesktopRequest,
         ended: @escaping @Sendable (DesktopEnd) -> Void) {
        self.client = client
        self.computer = computer
        self.request = request
        let (events, sendEvent) = AsyncStream<Event>.makeStream()
        (self.events, self.sendEvent) = (events, sendEvent)
        input = InputSender(send: driver.send)
        sound = request.playsSound ? StreamSound() : nil
        video = VideoDecoder(pictures: pictures) { sendEvent.yield(.picture($0)) }
        core = CoreConnection(driver: driver, video: video, sound: sound) { sendEvent.yield(.ended($0)) }
        state = OSAllocatedUnfairLock(initialState: State(ended: ended))
    }

    func open(began: @escaping @Sendable () -> Void) async throws(DesktopError) -> DesktopStream {
        Self.newest.withLock { newest in
            let previous = newest
            newest = Task { await self.run(after: previous, began: began) }
        }
        let result = await withTaskCancellationHandler {
            await answer.wait()
        } onCancel: {
            // Once the desktop was handed over, it's the caller's to stop.
            if answer.give(.failure(.host(.cancelled))) { stop() }
        }
        return try result.get()
    }

    /// Has it end, wherever it has got to.
    func stop() {
        let launching = state.withLock { state in
            state.isStopped = true
            state.ended = nil
            return state.launching
        }
        sendEvent.yield(.stop)
        launching?.cancel()
        core.interrupt()
    }

    /// This task is never cancelled, since it still has to put things right.
    private func run(after previous: Task<Void, Never>?, began: @Sendable () -> Void) async {
        await previous?.value
        guard !state.withLock({ $0.isStopped }) else { return }
        began()
        let launch: DesktopLaunch
        switch await launchDesktop() {
        case .success(let started): launch = started
        case .failure(let error):
            _ = answer.give(.failure(error))
            return
        }
        var wasSeen = false
        do throws(DesktopError) {
            try await start(launch)
            input.open()
            let isConnected: Bool
            (wasSeen, isConnected) = await untilEnded()
            // Now, since the library can take a while to stop.
            sound?.end()
            // Before the library stops, which sends the last of it.
            await input.close(isConnected: isConnected)
            await withCheckedContinuation { done in
                Self.worker.async { [core] in
                    core.stop()
                    done.resume()
                }
            }
        } catch {
            _ = answer.give(.failure(error))
        }
        // The library's threads have ended, so nobody else uses it.
        video.shutDown()
        sound?.end()
        // Don't leave a desktop running there that nobody saw.
        if launch.isFresh, !wasSeen { await client.quitDesktop(launch, on: computer) }
    }

    private func launchDesktop() async -> Result<DesktopLaunch, DesktopError> {
        let launching = Task { [client, computer, request] () -> Result<DesktopLaunch, DesktopError> in
            do throws(DesktopError) {
                return .success(try await client.launchDesktop(on: computer, request))
            } catch {
                return .failure(error)
            }
        }
        let isStopped = state.withLock { state in
            state.launching = launching
            return state.isStopped
        }
        if isStopped { launching.cancel() }
        return await launching.value
    }

    private func start(_ launch: DesktopLaunch) async throws(DesktopError) {
        let result = await withCheckedContinuation { (done: CheckedContinuation<Result<Void, DesktopError>, Never>) in
            Self.worker.async { [core] in
                do throws(DesktopError) {
                    try core.start(launch)
                    done.resume(returning: .success(()))
                } catch {
                    done.resume(returning: .failure(error))
                }
            }
        }
        try result.get()
    }

    /// Hands the desktop over at its first picture, and returns once it has
    /// ended or was stopped. Returns whether anybody got to see it, and
    /// whether it's still connected.
    private func untilEnded() async -> (wasSeen: Bool, isConnected: Bool) {
        var wasSeen = false
        for await event in events {
            switch event {
            case .picture(let size):
                wasSeen = answer.give(.success(DesktopStream(size: size, life: self)))
            case .ended(let code):
                if !answer.give(.failure(.didNotStart(.ended(code)))) {
                    let ended = state.withLock { state in
                        defer { state.ended = nil }
                        return state.ended
                    }
                    ended?(code == 0 ? .byHost : .lost)
                }
                return (wasSeen, false)
            case .stop:
                return (wasSeen, true)
            }
        }
        return (wasSeen, false)
    }
}

/// One answer, for one task that waits for it.
private final class Answer<Value: Sendable>: Sendable {
    private enum State {
        case none
        case waiting(CheckedContinuation<Value, Never>)
        case given(Value)
        case taken
    }

    private let state = OSAllocatedUnfairLock<State>(initialState: .none)

    /// Whether this is the first answer. Any later one is dropped.
    func give(_ value: Value) -> Bool {
        let (isFirst, waiting) = state.withLock { state -> (Bool, CheckedContinuation<Value, Never>?) in
            switch state {
            case .none:
                state = .given(value)
                return (true, nil)
            case .waiting(let continuation):
                state = .taken
                return (true, continuation)
            case .given, .taken:
                return (false, nil)
            }
        }
        waiting?.resume(returning: value)
        return isFirst
    }

    func wait() async -> Value {
        await withCheckedContinuation { continuation in
            let value = state.withLock { state -> Value? in
                if case .given(let value) = state {
                    state = .taken
                    return value
                }
                state = .waiting(continuation)
                return nil
            }
            if let value { continuation.resume(returning: value) }
        }
    }
}
