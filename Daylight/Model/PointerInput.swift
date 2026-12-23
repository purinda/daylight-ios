/// A button of the Mac's mouse.
enum PointerButton: CaseIterable, Hashable, Sendable {
    /// The button that clicks.
    case primary
    /// The button that right-clicks.
    case secondary
    case middle
    /// The buttons at the side of some mice, which go back and forward
    /// where the Mac's app has pages.
    case back, forward
}

/// What the desktop's pointer sends to the Mac, from touches or from a
/// trackpad or mouse joined to this device (section 4.4).
enum PointerInput: Hashable, Sendable {
    /// Moves the Mac's pointer by this many of the Mac's points, as a finger
    /// in Trackpad mode or a captured pointer moves it. Either may be a part
    /// of a point.
    case move(right: Double, down: Double)
    /// Puts the Mac's pointer at a place in its picture, as a tap in Touch
    /// mode or a pointer over the picture puts it: `x` runs from 0 at the
    /// picture's left edge to 1 at its right, and `y` from 0 at its top to 1
    /// at its bottom.
    case place(x: Double, y: Double)
    /// Presses a button where the Mac's pointer is, or lets go of it.
    case button(PointerButton, pressed: Bool)
    /// Scrolls what is under the Mac's pointer so that it moves by this
    /// many points, as two fingers dragging it move it: to the right and
    /// down, or to the left and up where negative. Either may be a part of
    /// a point.
    case scroll(right: Double, down: Double)
    /// Scrolls by notches of a mouse's wheel: what is under the Mac's
    /// pointer moves to the right and down, or to the left and up where
    /// negative. Either may be a part of a notch.
    case scrollNotches(right: Double, down: Double)
}
