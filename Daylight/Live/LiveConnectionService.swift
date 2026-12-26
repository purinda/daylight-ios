import DaylightDirect
import DaylightMedia
import DaylightPairing
import Foundation
import Network

/// Opens a paired desktop over LAN, or via a signed-in account when the
/// Mac is away. Neither the account nor an advertised address is a pairing.
@MainActor
final class LiveConnectionService: ConnectionService {
    /// Allow time for rendezvous, hole punching and the first decoded picture.
    static let internetDeadline: Duration = .seconds(35)
    static let deadline: Duration = .seconds(12)

    private let account: LiveAccountService?
    private let store: any PairedHostStore
    private let dialer: any DesktopDialing
    private let sound: DesktopSound
    private let playsSound: @MainActor () -> Bool
    private let allowsHEVC: Bool
    private let display: @MainActor () -> PictureDisplay
    private let pause: @Sendable (Duration) async throws -> Void

    /// Connects to the Macs whose pairings `store` keeps, with `dialer`.
    /// `playsSound` reads the current preference for each connection.
    /// `allowsHEVC` says whether a Mac may send HEVC, which is for a device
    /// that decodes it in hardware, as it says of itself unless a test says
    /// otherwise. Tests supply `pause`, the wait that the deadline is.
    init(store: any PairedHostStore, dialer: any DesktopDialing, account: LiveAccountService? = nil,
         sound: DesktopSound, playsSound: @escaping @MainActor () -> Bool,
         allowsHEVC: Bool = HardwareDecoding.supports(.hevc),
         display: @escaping @MainActor () -> PictureDisplay = { .current },
         pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        self.account = account
        self.dialer = dialer
        self.sound = sound
        self.playsSound = playsSound
        self.allowsHEVC = allowsHEVC
        self.display = display
        self.pause = pause
    }

    func connect(_ route: ConnectionRoute, picture: PictureSettings,
                 ended: @escaping @MainActor (SessionEnd) -> Void) async throws -> any DesktopSession {
        let (host, endpoint) = try place(of: route)
        guard let request = LaunchRequest(picture, allowsHEVC: allowsHEVC, playsSound: playsSound(),
                                          display: display(), local: !endpoint.isRemote) else {
            throw ConnectionFailure.unsupported
        }
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        let traceID = SessionLog.attemptID
        #endif
        let endings = Endings()
        let deadline = Deadline()
        let dialing = Task { [dialer] () async -> Result<any OpenDesktop, DialFailure> in
            do throws(DialFailure) {
                return .success(try await dialer.open(request, on: host, via: endpoint) { reason in
                    #if DAYLIGHT_SESSION_DIAGNOSTICS
                    if let traceID {
                        SessionLog.recordAppEvent(ConnectionEvent(.directCallback, id: traceID,
                                                                  reason: String(describing: reason)))
                    }
                    #endif
                    Task { @MainActor in endings.desktopEnded(reason) }
                })
            } catch {
                return .failure(error)
            }
        }
        let timer = Task { [pause] in
            do { try await pause(endpoint.isRemote ? Self.internetDeadline : Self.deadline) } catch { return }
            deadline.hasPassed = true
            dialing.cancel()
        }
        // The dialer gives up when cancelled, and nothing goes on until it
        // has, so that nothing is left connected.
        let dialed = await withTaskCancellationHandler { await dialing.value } onCancel: { dialing.cancel() }
        timer.cancel()

        switch dialed {
        case .success(let desktop):
            do {
                try Task.checkCancellation()
                // A desktop that ended as it opened was never open.
                if let reason = endings.early { throw ConnectionFailure(endedBeforeReady: reason) }
            } catch {
                #if DAYLIGHT_SESSION_DIAGNOSTICS
                if let traceID { SessionLog.recordAppEvent(ConnectionEvent(.launchCleanup, id: traceID)) }
                #endif
                desktop.stop()
                throw error
            }
            let session = LiveDesktopSession(desktop, sound: sound, ended: ended)
            endings.session = session
            return session
        case .failure(let failure):
            try Task.checkCancellation()
            switch ConnectionOutcome(failure) {
            // An internet failure should never tell someone to join the Mac's Wi-Fi.
            case .failed(.notFound) where endpoint.isRemote:
                if case .connection(.unreachable) = failure { throw ConnectionFailure.noPath }
                throw ConnectionFailure.notOnline
            case .failed(.noAnswer) where endpoint.isRemote: throw ConnectionFailure.notOnline
            case .failed(let failure): throw failure
            case .localNetworkDenied: throw LocalNetworkDenied()
            case .cancelled:
                // Nobody gave up but the clock.
                if deadline.hasPassed { throw ConnectionFailure.noPath }
                throw CancellationError()
            }
        }
    }

    private func place(of route: ConnectionRoute) throws(ConnectionFailure) -> (PairedHost, DesktopEndpoint) {
        switch route {
        case .local(let mac):
            guard mac.isPaired, let host = paired(mac.id),
                  let address = host.address.lastIPv4.flatMap(IPv4Address.init) else { throw .notFound }
            return (host, .local(address))
        case .internet(let mac):
            guard mac.isOnline else { throw .notOnline }
            // Discovery combines both stores. A Sunshine UUID can match an
            // account entry, but only a Daylight pairing can sign for it.
            guard let host = paired(mac.id), store.kind(of: host.hostID) == .mac,
                  let directory = account?.connectionDirectory() else { throw .noPath }
            return (host, .internet(directory))
        }
    }

    private func paired(_ mac: MacID) -> PairedHost? {
        guard let id = mac.hostID else { return nil }
        return store.pairedHosts.first { $0.hostID == id }
    }
}

/// Whether an attempt has run out of time.
@MainActor
private final class Deadline {
    var hasPassed = false
}

/// Where word that a desktop ended goes: to its session once there is one.
/// Until then it's kept, as a desktop that ends before its session exists
/// was never open.
@MainActor
private final class Endings {
    /// Why the desktop ended before its session was made, if it did.
    private(set) var early: EndReason?
    weak var session: LiveDesktopSession?

    func desktopEnded(_ reason: EndReason) {
        if let session {
            session.hostEnded(reason)
        } else {
            early = early ?? reason
        }
    }
}

/// A desktop that `LiveConnectionService` opened.
@MainActor
final class LiveDesktopSession: DesktopSession {
    /// The size of the pictures the Mac sends, in pixels.
    let pictureSize: CGSize
    /// The desktop's pictures. They would still give the newest one after
    /// the desktop has ended, so the desktop screen stops asking for them
    /// then: nothing of a desktop stays up once its session has ended.
    let pictures: (any DesktopPictures)?
    /// Whether the Mac takes this device's pointer and keys. One that
    /// doesn't drops what it's sent.
    let takesInput: Bool

    /// Nil once the desktop has ended.
    private var desktop: (any OpenDesktop)?
    private var ended: (@MainActor (SessionEnd) -> Void)?
    private var sharing: (any SharingChannel)?
    private var pointer: PointerMessages
    private var playback: DesktopPlayback?

    /// The session of `desktop`, which has shown its first picture.
    init(_ desktop: any OpenDesktop, sound: DesktopSound, ended: @escaping @MainActor (SessionEnd) -> Void) {
        self.desktop = desktop
        self.ended = ended
        pictureSize = desktop.pictureSize
        pictures = desktop.pictures
        takesInput = desktop.takesInput
        playback = DesktopPlayback(desktop.sound, on: sound)
        pointer = PointerMessages(width: Int(desktop.pictureSize.width), height: Int(desktop.pictureSize.height))
    }

    #if DAYLIGHT_SESSION_DIAGNOSTICS
    private let traceID = SessionLog.attemptID
    #endif

    /// A desktop nobody holds any more is ended, as if disconnected.
    deinit {
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        if desktop != nil, let traceID {
            SessionLog.recordAppEvent(ConnectionEvent(.sessionReleased, id: traceID))
        }
        #endif
        sharing?.stop()
        desktop?.stop()
    }

    /// The desktop ended other than by `disconnect()`. Only the first
    /// ending is reported.
    func hostEnded(_ reason: EndReason) {
        guard let ended else { return }
        close()
        ended(SessionEnd(reason))
    }

    func send(_ input: KeyboardInput) {
        guard let desktop, let messages = input.messages else { return }
        if desktop.send(messages) {
            (pictures as? any CursorPictures)?.cursor.accepted(messages.count)
        }
    }

    func send(_ input: PointerInput) {
        guard let desktop else { return }
        var motion: CursorMotion?
        let messages = pointer.messages(for: input) { motion = $0 }
        if !messages.isEmpty, desktop.send(messages) {
            (pictures as? any CursorPictures)?.cursor.accepted(messages.count, motion: motion)
        }
    }

    func startSharing(_ update: @escaping @MainActor (SharingUpdate) -> Void) {
        guard let desktop, sharing == nil else { return }
        sharing = desktop.openSharing { [weak self] event in
            guard self?.desktop != nil else { return }
            update(event)
        }
    }

    func retrySharing() { sharing?.retry() }
    func pasteToMac(_ text: String) { sharing?.sendText(text) }
    func sendFile(at url: URL) { sharing?.sendFile(at: url) }
    func cancelTransfer(_ id: FileTransfer.ID) { sharing?.cancel(id) }

    func disconnect() {
        let open = desktop
        close()
        open?.stop()
    }

    private func close() {
        playback = nil
        desktop = nil
        ended = nil
        sharing?.stop()
        sharing = nil
    }
}
