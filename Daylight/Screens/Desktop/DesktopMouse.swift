import CoreGraphics

/// Turns a mouse or trackpad joined to an iPad into what the Mac's pointer
/// does while it is over the desktop, the same way in both pointer modes
/// (section 4.4).
///
/// The Mac's pointer goes where the mouse is over the picture. Past the
/// picture's edge it stops at that edge until the mouse comes back.
///
/// `DesktopPointer` tells it of the mouse, and of where the picture is.
struct DesktopMouse: Sendable {
    /// Whether the Mac's pointer is where the mouse is.
    private(set) var isFollowed = false

    /// The mouse moved to `point`.
    mutating func moved(to point: CGPoint, over viewport: DesktopViewport) -> [PointerInput] {
        guard !viewport.shows(at: point) else {
            isFollowed = true
            return Self.place(nearest: point, in: viewport)
        }
        return left(at: point, over: viewport)
    }

    /// The mouse is no longer over the desktop but at `point`: past its
    /// edge, or over something that lies on it, such as the toolbar.
    mutating func left(at point: CGPoint, over viewport: DesktopViewport) -> [PointerInput] {
        guard isFollowed else { return [] }
        isFollowed = false
        // A mouse that left the picture quickly was last seen short of its
        // edge, and the Mac shows its Dock and hot corners only at the edge.
        return viewport.shows(at: point) ? [] : Self.place(nearest: point, in: viewport)
    }

    /// The Mac's pointer goes its own way: a finger moves it now, or a
    /// sheet has opened.
    mutating func letGo() {
        isFollowed = false
    }

    private static func place(nearest point: CGPoint, in viewport: DesktopViewport) -> [PointerInput] {
        viewport.nearestVisiblePlace(to: point).map { [.place(x: $0.x, y: $0.y)] } ?? []
    }
}
