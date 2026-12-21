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
        /// No answer, until cancelled.
        case wait
    }

    var outcome: Outcome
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
        case .wait:
            try await suspendUntilCancelled()
        }
        let session = FakeDesktopSession(ended: ended)
        self.session = session
        return session
    }
}

/// A desktop session that ends when told to, and keeps what the keyboard
/// sent.
@MainActor
final class FakeDesktopSession: DesktopSession {
    private let ended: @MainActor (SessionEnd) -> Void
    private(set) var isOpen = true
    /// What the keyboard sent, in order.
    private(set) var inputs: [KeyboardInput] = []

    init(ended: @escaping @MainActor (SessionEnd) -> Void) {
        self.ended = ended
    }

    func send(_ input: KeyboardInput) {
        guard isOpen else { return }
        inputs.append(input)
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
