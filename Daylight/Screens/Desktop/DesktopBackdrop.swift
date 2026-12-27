import SwiftUI

/// What the desktop screen shows of its Mac, behind the toolbar (section
/// 4.4): the Mac's picture, for as long as its session is open. A session
/// with no pictures, as the sample data's, has the artwork in their place.
///
/// Once a session has ended, nothing of its desktop stays on screen: the
/// alert that says why it ended is over black.
struct DesktopBackdrop: View {
    /// What the model has of the Mac's desktop, or nil if none has opened.
    let desktop: DesktopDisplay?
    /// Whether the session is open.
    let isOpen: Bool
    /// The name of the Mac whose desktop this is.
    let macName: String

    var body: some View {
        if let pictures = desktop?.pictures {
            if isOpen {
                DesktopPictureView(pictures: pictures, macName: macName, lastScreen: desktop?.lastScreen)
            } else {
                Color.black
            }
        } else {
            MacArtwork()
        }
    }
}

extension DesktopBackdrop {
    /// The backdrop as a pinch has it: its picture enlarged and moved, and
    /// cut off at the edges of the space it had. The picture is laid out as
    /// it is when whole, so a pinch only changes how the layer that draws it
    /// is put on screen.
    func magnified(_ magnification: DesktopMagnification) -> some View {
        scaleEffect(magnification.scale)
            .offset(magnification.offset)
            .clipped()
    }
}
