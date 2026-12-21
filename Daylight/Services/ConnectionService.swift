/// How the app reaches a Mac.
enum ConnectionRoute: Equatable, Sendable {
    /// Straight to the Mac on this network, with no account (C3).
    case local(NearbyMac)
    /// Over the internet, through the account's rendezvous.
    case internet(AccountMac)
}

/// Why a connection couldn't be made (section 4.6).
enum ConnectionFailure: Error, Equatable, Sendable {
    /// Not found on this network.
    case notFound
    /// Not online on the account.
    case notOnline
    /// Another device is connected.
    case busy
    /// The Mac doesn't allow connections from this device.
    case blocked
    /// This device or the Mac needs a Daylight update.
    case incompatible
    /// The Mac can't show the chosen resolution or bitrate.
    case unsupported
    /// No way through the network was found.
    case noPath
}

/// Why a desktop session ended (section 4.6).
enum SessionEnd: Equatable, Sendable {
    /// The Mac's owner ended the session.
    case endedByHost
    /// The Mac stopped allowing this device.
    case revoked
    /// The Mac stopped hosting.
    case hostStopped
    /// The connection was lost, timed out, or failed in its media or
    /// protocol.
    case lost
    /// The app moved to the background (A7). The app ends the session
    /// itself; the service never reports this.
    case background
}

/// A desktop session that is open.
@MainActor
protocol DesktopSession: AnyObject {
    /// Types or presses on the Mac what this device's keyboard or the
    /// desktop's key row sent.
    func send(_ input: KeyboardInput)
    /// Ends the session from this device. Nothing is reported after this.
    func disconnect()
}

/// Opens desktop sessions with paired Macs.
@MainActor
protocol ConnectionService: AnyObject {
    /// Connects to a Mac by `route`, asking for the picture its settings
    /// choose, within the same 12-second deadline as the Mac client, and
    /// returns once the desktop is ready. Calls `ended` once if the session
    /// later ends other than by `disconnect()`. Throws `ConnectionFailure`,
    /// or `CancellationError` when cancelled.
    func connect(_ route: ConnectionRoute, picture: PictureSettings,
                 ended: @escaping @MainActor (SessionEnd) -> Void) async throws -> any DesktopSession
}
