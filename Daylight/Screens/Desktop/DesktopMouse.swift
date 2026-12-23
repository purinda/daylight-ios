import CoreGraphics

/// Turns a mouse or trackpad joined to an iPad into what the Mac's pointer
/// does while it is over the desktop, the same way in both pointer modes
/// (section 4.4). Only a pinch differs: it zooms the view in Touch mode and
/// does nothing in Trackpad mode, as fingers on the screen do.
///
/// The Mac's pointer goes where the mouse is over the picture. Past the
/// picture's edge it stops at that edge until the mouse comes back, or goes
/// along it while a button is down. A button that goes down on the black
/// beside the picture does nothing, however far the mouse then goes.
///
/// `DesktopPointer` tells it of the mouse, and of where the picture is. It
/// never leaves a button down on the Mac: each goes up when it does on the
/// mouse, when the system takes the mouse away and when it is told to let
/// go.
struct DesktopMouse: Sendable {
    /// What the mouse does from when its first button goes down until its
    /// last comes up.
    private enum Press: Sendable {
        /// No button is down.
        case none
        /// It works the Mac.
        case works
        /// Nothing more: it began on the black, or was told to let go.
        case spent
    }

    private var press = Press.none
    /// The buttons it holds down on the Mac.
    private(set) var held: Set<PointerButton> = []
    /// Whether the Mac's pointer is where the mouse is.
    private(set) var isFollowed = false
    /// Whether a scroll is under way that works the Mac.
    private var isScrolling = false
    /// Whether a pinch on the trackpad is under way that zooms the view.
    private(set) var isPinching = false

    // MARK: Moving

    /// The mouse moved to `point`, with no button down.
    mutating func moved(to point: CGPoint, over viewport: DesktopViewport) -> [PointerInput] {
        guard press == .none else { return [] }
        guard !viewport.shows(at: point) else {
            isFollowed = true
            return Self.place(nearest: point, in: viewport)
        }
        return left(at: point, over: viewport)
    }

    /// The mouse is no longer over the desktop but at `point`: past its
    /// edge, or over something that lies on it, such as the toolbar.
    mutating func left(at point: CGPoint, over viewport: DesktopViewport) -> [PointerInput] {
        guard press == .none, isFollowed else { return [] }
        isFollowed = false
        // A mouse that left the picture quickly was last seen short of its
        // edge, and the Mac shows its Dock and hot corners only at the edge.
        return viewport.shows(at: point) ? [] : Self.place(nearest: point, in: viewport)
    }

    // MARK: Buttons

    /// A button went down at `point`. `buttons` are all that are now down.
    mutating func pressed(_ buttons: Set<PointerButton>, at point: CGPoint,
                          over viewport: DesktopViewport) -> [PointerInput] {
        isPinching = false
        if press == .none { press = viewport.shows(at: point) ? .works : .spent }
        return dragged(to: point, buttons: buttons, over: viewport)
    }

    /// The mouse moved to `point` with a button down, or another went down
    /// or came up. `buttons` are all that are now down, or nil if they are
    /// the same as before.
    mutating func dragged(to point: CGPoint, buttons: Set<PointerButton>?,
                          over viewport: DesktopViewport) -> [PointerInput] {
        guard press == .works else { return [] }
        let place = Self.place(nearest: point, in: viewport)
        isFollowed = !place.isEmpty
        guard let buttons else { return place }
        var sent = place + release(held.subtracting(buttons))
        guard isFollowed else { return sent }
        for button in PointerButton.allCases where buttons.contains(button) && !held.contains(button) {
            held.insert(button)
            sent.append(.button(button, pressed: true))
        }
        return sent
    }

    /// The last button that was down came up, at `point`.
    mutating func released(at point: CGPoint, over viewport: DesktopViewport) -> [PointerInput] {
        let sent = dragged(to: point, buttons: [], over: viewport)
        press = .none
        isFollowed = isFollowed && viewport.shows(at: point)
        return sent
    }

    // MARK: Scrolling

    /// The mouse's wheel, or two fingers on the trackpad, began to scroll.
    mutating func scrollBegan() {
        isScrolling = true
    }

    /// The scroll moves what is at `point` by `movement`. It does nothing on
    /// the black beside the picture, or while a button is down or the
    /// fingers pinch.
    mutating func scrolled(by movement: CGPoint, at point: CGPoint, over viewport: DesktopViewport) -> [PointerInput] {
        guard isScrolling, !isPinching, press == .none, movement != .zero, viewport.shows(at: point) else { return [] }
        isFollowed = true
        return Self.place(nearest: point, in: viewport) + [.scroll(right: movement.x, down: movement.y)]
    }

    // MARK: Pinching

    /// Two fingers began to pinch on the trackpad, with the mouse at
    /// `point`. Where they began decides whether they zoom the view, as the
    /// picture may grow smaller than where the mouse is before they end.
    mutating func pinchBegan(at point: CGPoint, over viewport: DesktopViewport) {
        isPinching = press == .none && viewport.shows(at: point)
    }

    mutating func pinchEnded() {
        isPinching = false
    }

    // MARK: Letting go

    /// Lets go of what it holds, and does nothing more until its buttons
    /// are up: a finger has come down, a sheet has opened, the app has left
    /// the front, or the desktop has closed. A scroll or a pinch under way
    /// ends too.
    /// The Mac's pointer goes its own way until the mouse next moves.
    mutating func letGo() -> [PointerInput] {
        if press != .none { press = .spent }
        isScrolling = false
        isPinching = false
        isFollowed = false
        return release(held)
    }

    /// The system took the mouse away, buttons and all.
    mutating func cancelled() -> [PointerInput] {
        let sent = letGo()
        press = .none
        return sent
    }

    private mutating func release(_ buttons: Set<PointerButton>) -> [PointerInput] {
        held.subtract(buttons)
        return PointerButton.allCases.filter(buttons.contains).map { .button($0, pressed: false) }
    }

    private static func place(nearest point: CGPoint, in viewport: DesktopViewport) -> [PointerInput] {
        viewport.nearestVisiblePlace(to: point).map { [.place(x: $0.x, y: $0.y)] } ?? []
    }
}
