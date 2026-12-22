import CoreGraphics

/// What the desktop shows of its Mac: from when a session opens until the
/// desktop closes, so the last picture stays behind the alert that says why
/// a session ended.
struct DesktopDisplay {
    /// The size of the Mac's picture, in pixels.
    let pictureSize: CGSize
    /// The Mac's pictures, or nil when the session has none to show: the
    /// desktop then shows its artwork.
    let pictures: (any DesktopPictures)?
    /// Whether the Mac takes this device's pointer and keys.
    let takesInput: Bool
}

extension DesktopDisplay {
    @MainActor
    init(_ session: any DesktopSession) {
        self.init(pictureSize: session.pictureSize, pictures: session.pictures, takesInput: session.takesInput)
    }
}
