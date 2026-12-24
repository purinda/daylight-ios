import DaylightMedia
import Foundation
import GameStream
import UIKit

/// Opens the desktops of paired computers running Sunshine, on this
/// network.
@MainActor
final class SunshineConnectionService: ConnectionService {
    /// Sunshine may have to wake a display and start an encoder, and each
    /// of the library's stages has its own wait.
    static let deadline: Duration = .seconds(35)

    private let store: SunshineStore
    private let desktops: any SunshineDesktopOpening
    private let sound: DesktopSound
    private let playsSound: @MainActor () -> Bool
    private let allowsHEVC: Bool
    private let pause: @Sendable (Duration) async throws -> Void
    private let unfinished: UnfinishedWork

    /// `playsSound` says whether a desktop opened now has sound. Tests
    /// supply `pause`, the wait that the deadline is, and `time`.
    init(store: SunshineStore, desktops: any SunshineDesktopOpening, sound: DesktopSound = DesktopSound(),
         playsSound: @escaping @MainActor () -> Bool, allowsHEVC: Bool = HardwareDecoding.supports(.hevc),
         time: any BackgroundTime = SystemBackgroundTime(), center: NotificationCenter = .default,
         pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        self.desktops = desktops
        self.sound = sound
        self.playsSound = playsSound
        self.allowsHEVC = allowsHEVC
        self.pause = pause
        unfinished = UnfinishedWork(time: time, center: center) {
            await desktops.untilIdle()
            await sound.untilIdle()
        }
    }

    func connect(_ route: ConnectionRoute, picture: PictureSettings,
                 ended: @escaping @MainActor (SessionEnd) -> Void) async throws -> any DesktopSession {
        guard case .local(let found) = route, found.isPaired, let id = found.id.hostID,
              let computer = store.computers.first(where: { $0.id == id }) else { throw ConnectionFailure.notFound }
        guard picture.bitrate.isValid else { throw ConnectionFailure.unsupported }
        let request = DesktopRequest(width: picture.resolution.width, height: picture.resolution.height,
                                     frameRate: PictureSettings.frameRate, kilobits: picture.kilobits,
                                     allowsHEVC: allowsHEVC, playsSound: playsSound())
        unfinished.begin()

        let ending = Ending()
        // The desktop before may still be ending, which isn't this one's
        // time.
        let (turn, itsTurn) = AsyncStream<Void>.makeStream()
        let opening = Task { [desktops] () async -> Result<any OpenSunshineDesktop, DesktopError> in
            do throws(DesktopError) {
                return .success(try await desktops.open(computer, request, began: { itsTurn.yield() }, ended: { end in
                    Task { @MainActor in ending.desktopEnded(end) }
                }))
            } catch {
                return .failure(error)
            }
        }
        let timer = Task { [pause] in
            for await _ in turn { break }
            do {
                try Task.checkCancellation()
                try await pause(Self.deadline)
            } catch { return }
            opening.cancel()
        }
        let opened = await withTaskCancellationHandler { await opening.value } onCancel: { opening.cancel() }
        timer.cancel()

        switch opened {
        case .success(let desktop):
            do {
                try Task.checkCancellation()
                // One that ended as it opened was never open.
                if ending.isEarly { throw ConnectionFailure.desktopDidNotStart }
            } catch {
                desktop.stop()
                throw error
            }
            let session = SunshineDesktopSession(desktop, sound: sound, ended: ended)
            ending.session = session
            return session
        case .failure(let error):
            try Task.checkCancellation()
            throw Self.failure(error)
        }
    }

    private static func failure(_ error: DesktopError) -> any Error {
        switch error {
        case .otherAppRunning: ConnectionFailure.otherAppRunning
        case .didNotStart: ConnectionFailure.desktopDidNotStart
        case .host(let error):
            switch error {
            case .unreachable, .timedOut, .invalidReply, .refused, .unverified: ConnectionFailure.notFound
            case .notPaired: ConnectionFailure.notPaired
            case .localNetworkDenied: LocalNetworkDenied()
            // Nobody gave up but the clock.
            case .cancelled: ConnectionFailure.desktopDidNotStart
            // The last is this device's key failing, and the rest are
            // pairing's.
            case .wrongPIN, .pinExpired, .busy, .declined, .daylightMac, .failed: ConnectionFailure.desktopDidNotStart
            }
        }
    }
}

/// Where word that a desktop ended goes: to its session once there is one.
@MainActor
private final class Ending {
    private(set) var isEarly = false
    weak var session: SunshineDesktopSession?

    func desktopEnded(_ end: DesktopEnd) {
        if let session { session.hostEnded(end) } else { isEarly = true }
    }
}

/// A desktop that `SunshineConnectionService` opened.
@MainActor
final class SunshineDesktopSession: DesktopSession {
    let pictureSize: CGSize
    let pictures: (any DesktopPictures)?
    /// Sunshine doesn't say whether it does, and by default it does.
    let takesInput = true

    /// Nil once the desktop has ended.
    private var desktop: (any OpenSunshineDesktop)?
    private var ended: (@MainActor (SessionEnd) -> Void)?
    private let sound: DesktopSound
    private var input: SunshineInput

    init(_ desktop: any OpenSunshineDesktop, sound: DesktopSound, ended: @escaping @MainActor (SessionEnd) -> Void) {
        self.desktop = desktop
        self.sound = sound
        self.ended = ended
        pictureSize = desktop.pictureSize
        pictures = desktop.pictures
        input = SunshineInput(width: Int(desktop.pictureSize.width), height: Int(desktop.pictureSize.height))
        if let stream = desktop.sound { sound.play(stream) }
    }

    /// A desktop nobody holds any more is ended, as if disconnected.
    deinit {
        guard let desktop else { return }
        if let stream = desktop.sound { sound.stop(stream) }
        desktop.stop()
    }

    /// The desktop ended other than by `disconnect()`.
    func hostEnded(_ end: DesktopEnd) {
        guard let ended else { return }
        close()
        ended(end == .byHost ? .endedByHost : .lost)
    }

    func send(_ input: PointerInput) {
        guard let desktop else { return }
        self.input.inputs(for: input).forEach(desktop.send)
    }

    func send(_ input: KeyboardInput) {
        guard let desktop else { return }
        self.input.inputs(for: input).forEach(desktop.send)
    }

    // Sunshine shares neither a clipboard nor files, and its desktop offers
    // neither.
    func startSharing(_ update: @escaping @MainActor (SharingUpdate) -> Void) {}
    func retrySharing() {}
    func pasteToMac(_ text: String) {}
    func sendFile(at url: URL) {}
    func cancelTransfer(_ id: FileTransfer.ID) {}

    func disconnect() { close() }

    private func close() {
        guard let desktop else { return }
        self.desktop = nil
        ended = nil
        if let stream = desktop.sound { sound.stop(stream) }
        desktop.stop()
    }
}
