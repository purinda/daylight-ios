import CoreGraphics

/// What the desktop screen knows of its Mac's desktop, from when a session
/// opens until the screen closes.
///
/// Once the session has ended the screen shows none of it: the alert that
/// says why is over black. This is kept until then so that the screen can
/// tell such a desktop from one that had no pictures, which shows its
/// artwork.
struct DesktopDisplay {
    /// The size of the Mac's picture, in pixels.
    let pictureSize: CGSize
    /// The Mac's pictures, or nil when the session has none to show: the
    /// desktop then shows its artwork.
    let pictures: (any DesktopPictures)?
    /// Whether the Mac takes this device's pointer and keys.
    let takesInput: Bool
    var lastScreen: LastScreenCapture?
}

extension DesktopDisplay {
    @MainActor
    init(_ session: any DesktopSession) {
        self.init(pictureSize: session.pictureSize, pictures: session.pictures, takesInput: session.takesInput)
    }
}
