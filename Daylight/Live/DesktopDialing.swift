import CoreGraphics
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
    /// Whether the Mac takes this device's pointer and keys.
    var takesInput: Bool { get }

    /// Sends pointer and key messages to the Mac, in order. False, having
    /// sent none, if the Mac doesn't take input from this device.
    @discardableResult
    func send(_ input: [InputMessage]) -> Bool

    /// Ends the desktop. The Mac hears of it, and nothing is reported
    /// after this.
    func stop()
}

/// Opens a paired Mac's desktop over a direct connection, as DaylightDirect
/// and DaylightMedia do over the network. Tests use a stand-in.
protocol DesktopDialing: Sendable {
    /// Connects to the Mac of `host` at `address` on this network, asks it
    /// for `request` and plays what it sends. Returns once the first
    /// picture has been decoded.
    ///
    /// `ended` is called once, on any thread, if the desktop ends other
    /// than by `stop()`. That may be before this returns.
    ///
    /// Cancelling the task gives up at whichever step it has reached. The
    /// connection then closes, and nothing is left running.
    func open(_ request: LaunchRequest, on host: PairedHost, at address: IPv4Address,
              ended: @escaping @Sendable (EndReason) -> Void) async throws(DialFailure) -> any OpenDesktop
}
