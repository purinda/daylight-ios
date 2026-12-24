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
    /// Found on this network, but it didn't answer the request to connect. A
    /// Mac refuses in silence, as when its owner turned off Allow Connections
    /// for this device, and one whose Daylight is too old doesn't hear the
    /// request.
    case noAnswer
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
    /// A computer running Sunshine is showing an application other than its
    /// desktop. This and the next two are only for those computers.
    case otherAppRunning
    /// Sunshine couldn't start its desktop.
    case desktopDidNotStart
    /// Sunshine no longer accepts this device.
    case notPaired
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

import CoreVideo
import Foundation

/// Where a computer says its pointer is.
enum ReportedPointer: Equatable, Sendable {
    /// At this place in its desktop's picture.
    case shown(PicturePlace)
    /// On a display that the picture doesn't show.
    case elsewhere
}

/// A desktop's pictures, as they are decoded, and where the computer's
/// pointer is in them.
protocol DesktopPictures: AnyObject, Sendable {
    /// Gives `show` the newest picture at once, and then each later one as
    /// soon as it is decoded, in order and one at a time. It takes the place
    /// of the `show` given before, which isn't called again once this
    /// returns. Nil only stops the one before.
    ///
    /// `show` is called on the thread that calls this, and after that off
    /// the main thread, where it shouldn't wait for another thread. The
    /// pixels are the decoder's: show them, but never write to them. Once
    /// the session has ended no more pictures come.
    func show(_ show: (@Sendable (CVPixelBuffer) -> Void)?)

    /// Has the computer say where its pointer is, and gives `take` the place
    /// at once and again each time it moves, in order and one at a time. It
    /// takes the place of the `take` given before, which isn't called again
    /// once this returns. Nil only stops the one before.
    ///
    /// `take` is called off the main thread, where it shouldn't wait for
    /// another thread. A computer that can't say never has it called.
    func followPointer(_ take: (@Sendable (ReportedPointer) -> Void)?)
}

extension DesktopPictures {
    /// For a computer that can't say, such as one that runs Sunshine.
    func followPointer(_ take: (@Sendable (ReportedPointer) -> Void)?) {}
}

/// A desktop session that is open.
@MainActor
protocol DesktopSession: AnyObject {
    /// The size of the Mac's picture, in pixels. The desktop keeps its
    /// shape.
    var pictureSize: CGSize { get }
    /// The Mac's pictures, or nil for a session with none to show, as a
    /// fake's has: the desktop then shows its artwork.
    var pictures: (any DesktopPictures)? { get }
    /// Whether the Mac takes this device's pointer and keys. One that
    /// doesn't drops what it is sent.
    var takesInput: Bool { get }
    /// Moves the Mac's pointer, presses its buttons or scrolls, as touches
    /// or a trackpad or mouse joined to this device ask.
    func send(_ input: PointerInput)
    /// Types or presses on the Mac what this device's keyboard or the
    /// desktop's key row sent.
    func send(_ input: KeyboardInput)
    /// Starts reporting what the Mac allows this device to share and how
    /// files move, until sharing stops or the session ends (section 4.5).
    /// Files from the Mac are saved in `ReceivedFolder`. Nothing else is
    /// written to Documents.
    func startSharing(_ update: @escaping @MainActor (SharingUpdate) -> Void)
    /// Try Again, once sharing was reported unreachable: tries to reach it
    /// again, and reports what the Mac allows or that it still can't.
    func retrySharing()
    /// Paste to Mac: puts `text` on the Mac's clipboard.
    func pasteToMac(_ text: String)
    /// Send a File: sends the file the document picker gave, opening it
    /// with security-scoped access, and reports its transfer. Files over
    /// 8 GB aren't sent (A11).
    func sendFile(at url: URL)
    /// Cancels a transfer on its way, and reports it cancelled.
    func cancelTransfer(_ id: FileTransfer.ID)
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
