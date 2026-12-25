import CoreGraphics
import DaylightAccount
import DaylightDirect
import DaylightInput
import DaylightPairing
import Network

/// A desktop that is open and has shown its first picture.
protocol OpenDesktop: Sendable {
    /// The size of the pictures the Mac sends, in pixels.
    var pictureSize: CGSize { get }
    /// The pictures, as they are decoded.
    var pictures: any DesktopPictures { get }
    /// Nil when Sound is off or the Mac has not granted audio.
    var sound: (any SoundStream)? { get }
    /// Whether the Mac takes this device's pointer and keys.
    var takesInput: Bool { get }

    /// Sends pointer and key messages to the Mac, in order. False, having
    /// sent none, if the Mac doesn't take input from this device.
    @discardableResult
    func send(_ input: [InputMessage]) -> Bool

    @MainActor
    func openSharing(_ update: @escaping @MainActor @Sendable (SharingUpdate) -> Void) -> any SharingChannel

    /// Ends the desktop. The Mac hears of it, and nothing is reported
    /// after this.
    func stop()
}

/// A verified LAN address or the signed-in directory. Both routes require
/// the same pairing, identity and pinned certificate.
enum DesktopEndpoint: Sendable {
    case local(IPv4Address)
    case internet(DirectoryClient)

    var isRemote: Bool {
        if case .internet = self { return true }
        return false
    }
}

/// Opens a paired Mac's desktop over a direct connection, as DaylightDirect
/// and DaylightMedia do over the network. Tests use a stand-in.
protocol DesktopDialing: Sendable {
    /// Connects to the Mac of `host` via `endpoint`, asks it
    /// for `request` and plays what it sends. Returns once the first
    /// picture has been decoded.
    ///
    /// `ended` is called once, on any thread, if the desktop ends other
    /// than by `stop()`. That may be before this returns.
    ///
    /// Cancelling the task gives up at whichever step it has reached. The
    /// connection then closes, and nothing is left running.
    func open(_ request: LaunchRequest, on host: PairedHost, via endpoint: DesktopEndpoint,
              ended: @escaping @Sendable (EndReason) -> Void) async throws(DialFailure) -> any OpenDesktop
}
