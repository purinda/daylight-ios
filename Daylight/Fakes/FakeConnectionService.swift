import Foundation

/// Connections that answer as they are told, for previews and tests. They
/// never contact a Mac.
@MainActor
final class FakeConnectionService: ConnectionService {
    /// How a connection attempt ends.
    enum Outcome {
        case connect
        /// Connects after a while, for running the app on sample data.
        case connectAfter(Duration)
        case fail(ConnectionFailure)
        /// iOS denies Local Network access, which isn't a reason one Mac
        /// can't be connected to.
        case localNetworkDenied
        /// No answer, until cancelled.
        case wait
    }

    var outcome: Outcome
    /// What sessions report when sharing starts: by default, clipboard
    /// and files both ways.
    var sharing: [SharingUpdate] = [.permissions(.all)]
    /// The pictures of the desktops it opens. None by default, and a
    /// desktop then shows its artwork.
    var desktopPictures: (any DesktopPictures)?
    private(set) var routes: [ConnectionRoute] = []
    /// The picture asked for by each connection, in order.
    private(set) var pictures: [PictureSettings] = []
    /// The session of the last connection made.
    private(set) var session: FakeDesktopSession?

    init(outcome: Outcome = .connect) {
        self.outcome = outcome
    }

    func connect(_ route: ConnectionRoute, picture: PictureSettings,
                 ended: @escaping @MainActor (SessionEnd) -> Void) async throws -> any DesktopSession {
        routes.append(route)
        pictures.append(picture)
        switch outcome {
        case .connect:
            break
        case .connectAfter(let delay):
            try await Task.sleep(for: delay)
        case .fail(let failure):
            throw failure
        case .localNetworkDenied:
            throw LocalNetworkDenied()
        case .wait:
            try await suspendUntilCancelled()
        }
        let session = FakeDesktopSession(picture: picture, pictures: desktopPictures, sharing: sharing, ended: ended)
        self.session = session
        return session
    }
}

/// A desktop session that ends when told to, keeps what it was asked to
/// send, and reports sharing as told. It never touches the clipboard or a
/// file.
@MainActor
final class FakeDesktopSession: DesktopSession {
    private let ended: @MainActor (SessionEnd) -> Void
    private let sharingStart: [SharingUpdate]
    private var sharingUpdate: (@MainActor (SharingUpdate) -> Void)?
    private(set) var isOpen = true
    /// The size of the picture that was asked for, in pixels.
    let pictureSize: CGSize
    /// The desktop's pictures, or nil for its artwork.
    let pictures: (any DesktopPictures)?
    /// Whether the Mac takes this device's pointer and keys.
    var takesInput = true
    /// What the keyboard sent, in order.
    private(set) var inputs: [KeyboardInput] = []
    /// What the pointer sent, in order.
    private(set) var pointerInputs: [PointerInput] = []
    /// The text of each Paste to Mac.
    private(set) var pastes: [String] = []
    /// The files asked to be sent.
    private(set) var sentFiles: [URL] = []
    /// The transfers asked to be cancelled.
    private(set) var cancelledTransfers: [FileTransfer.ID] = []
    /// How many times sharing was tried again.
    private(set) var sharingRetries = 0
    /// Each transfer as last reported, to report it cancelled.
    private var transfers: [FileTransfer.ID: FileTransfer] = [:]

    init(picture: PictureSettings = PictureSettings(), pictures: (any DesktopPictures)? = nil,
         sharing: [SharingUpdate] = [.permissions(.all)], ended: @escaping @MainActor (SessionEnd) -> Void) {
        self.pictures = pictures
        pictureSize = CGSize(width: picture.resolution.width, height: picture.resolution.height)
        sharingStart = sharing
        self.ended = ended
    }

    /// A Mac that doesn't take this device's input drops what it is sent.
    func send(_ input: KeyboardInput) {
        guard isOpen, takesInput else { return }
        inputs.append(input)
    }

    func send(_ input: PointerInput) {
        guard isOpen, takesInput else { return }
        pointerInputs.append(input)
    }

    func startSharing(_ update: @escaping @MainActor (SharingUpdate) -> Void) {
        sharingUpdate = update
        sharingStart.forEach(report)
    }

    func retrySharing() {
        guard isOpen else { return }
        sharingRetries += 1
    }

    func pasteToMac(_ text: String) {
        guard isOpen else { return }
        pastes.append(text)
    }

    func sendFile(at url: URL) {
        guard isOpen else { return }
        sentFiles.append(url)
    }

    func cancelTransfer(_ id: FileTransfer.ID) {
        guard isOpen else { return }
        cancelledTransfers.append(id)
        guard var transfer = transfers[id], case .moving = transfer.state else { return }
        transfer.state = .cancelled
        report(.transfer(transfer))
    }

    /// Reports a change in sharing, as the Mac would.
    func report(_ update: SharingUpdate) {
        guard isOpen else { return }
        if case .transfer(let transfer) = update {
            transfers[transfer.id] = transfer
        }
        sharingUpdate?(update)
    }

    func disconnect() {
        isOpen = false
    }

    /// Ends the session from the Mac's side, as the connection would report.
    func end(_ reason: SessionEnd) {
        guard isOpen else { return }
        isOpen = false
        ended(reason)
    }
}
