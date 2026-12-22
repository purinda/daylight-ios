import DaylightDirect
import DaylightMedia
import DaylightPairing
import Foundation
import Network

/// Opens desktops of paired Macs on this network, as `ConnectionService`
/// says, over DaylightDirect's direct connection. It needs no account.
///
/// A Mac is reached at the address it last proved itself from, which
/// discovery's check keeps with its pairing. What the Mac says its name or
/// address is, is never used: only a Mac that holds the pairing's
/// certificate can answer.
///
/// The whole attempt takes 12 seconds at most. Cancelling it, or running
/// out of time, gives up at whichever step it has reached, and leaves
/// nothing connected.
///
/// Macs on the account, over the internet, aren't reached yet.
@MainActor
final class LiveConnectionService: ConnectionService {
    /// The longest an attempt may take, as in the Mac client.
    static let deadline: Duration = .seconds(12)

    private let store: any PairedHostStore
    private let dialer: any DesktopDialing
    private let allowsHEVC: Bool
    private let pause: @Sendable (Duration) async throws -> Void

    /// Connects to the Macs whose pairings `store` keeps, with `dialer`.
    /// `allowsHEVC` says whether a Mac may send HEVC, which is for a device
    /// that decodes it in hardware, as it says of itself unless a test says
    /// otherwise. Tests supply `pause`, the wait that the deadline is.
    init(store: any PairedHostStore, dialer: any DesktopDialing,
         allowsHEVC: Bool = HardwareDecoding.supports(.hevc),
         pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        self.dialer = dialer
        self.allowsHEVC = allowsHEVC
        self.pause = pause
    }

    func connect(_ route: ConnectionRoute, picture: PictureSettings,
                 ended: @escaping @MainActor (SessionEnd) -> Void) async throws -> any DesktopSession {
        let (host, address) = try place(of: route)
        guard let request = LaunchRequest(picture, allowsHEVC: allowsHEVC) else { throw ConnectionFailure.unsupported }
        let endings = Endings()
        let deadline = Deadline()
        let dialing = Task { [dialer] () async -> Result<any OpenDesktop, DialFailure> in
            do throws(DialFailure) {
                return .success(try await dialer.open(request, on: host, at: address) { reason in
                    Task { @MainActor in endings.desktopEnded(reason) }
                })
            } catch {
                return .failure(error)
            }
        }
        let timer = Task { [pause] in
            do { try await pause(Self.deadline) } catch { return }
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
                desktop.stop()
                throw error
            }
            let session = LiveDesktopSession(desktop, ended: ended)
            endings.session = session
            return session
        case .failure(let failure):
            try Task.checkCancellation()
            switch ConnectionOutcome(failure) {
            case .failed(let failure): throw failure
            case .localNetworkDenied: throw LocalNetworkDenied()
            case .cancelled:
                // Nobody gave up but the clock.
                if deadline.hasPassed { throw ConnectionFailure.noPath }
                throw CancellationError()
            }
        }
    }

    /// The pairing of the Mac that `route` leads to, and the address it
    /// last proved itself from.
    private func place(of route: ConnectionRoute) throws(ConnectionFailure) -> (PairedHost, IPv4Address) {
        // Nothing reaches a Mac over the internet yet.
        guard case .local(let mac) = route else { throw .noPath }
        guard mac.isPaired, let id = mac.id.hostID,
              let host = store.pairedHosts.first(where: { $0.hostID == id }),
              let address = host.address.lastIPv4.flatMap(IPv4Address.init) else { throw .notFound }
        return (host, address)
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
///
/// Sharing isn't built yet, so it can't be reached: the desktop says so
/// when asked, and each time it's tried again. It never says that the Mac
/// turned sharing off, which nobody knows.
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
    private var sharing: (@MainActor (SharingUpdate) -> Void)?
    private var pointer: PointerMessages

    /// The session of `desktop`, which has shown its first picture.
    init(_ desktop: any OpenDesktop, ended: @escaping @MainActor (SessionEnd) -> Void) {
        self.desktop = desktop
        self.ended = ended
        pictureSize = desktop.pictureSize
        pictures = desktop.pictures
        takesInput = desktop.takesInput
        pointer = PointerMessages(width: Int(desktop.pictureSize.width), height: Int(desktop.pictureSize.height))
    }

    /// A desktop nobody holds any more is ended, as if disconnected.
    deinit {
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
        desktop.send(messages)
    }

    func send(_ input: PointerInput) {
        guard let desktop else { return }
        let messages = pointer.messages(for: input)
        if !messages.isEmpty { desktop.send(messages) }
    }

    func startSharing(_ update: @escaping @MainActor (SharingUpdate) -> Void) {
        guard desktop != nil else { return }
        sharing = update
        update(.unreachable)
    }

    func retrySharing() {
        sharing?(.unreachable)
    }

    // Nothing is shared while sharing can't be reached.
    func pasteToMac(_ text: String) {}
    func sendFile(at url: URL) {}
    func cancelTransfer(_ id: FileTransfer.ID) {}

    func disconnect() {
        desktop?.stop()
        close()
    }

    private func close() {
        desktop = nil
        ended = nil
        sharing = nil
    }
}
