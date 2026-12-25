import DaylightInput

/// Turns what one desktop's pointer sends into DaylightInput's messages,
/// and keeps what is too small to send for the next.
///
/// The Mac moves its pointer by whole points and scrolls by whole points or
/// notches, so a part of one waits until the rest has come.
struct PointerMessages {
    /// The size of the Mac's picture, in pixels.
    private let width: Int
    private let height: Int
    private var scrolling = Scrolling()
    /// The parts of a point that haven't been sent, less than one either
    /// way.
    private var right = 0.0
    private var down = 0.0

    /// For a desktop whose picture is `width` by `height` pixels.
    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// The messages that do `input` on the Mac, in order. None if there is
    /// nothing whole to send yet, or if the Mac has no way to take it: a
    /// number that isn't finite, or a place in a picture with no size.
    mutating func messages(for input: PointerInput, record: (CursorMotion) -> Void = { _ in }) -> [InputMessage] {
        switch input {
        case .move(let right, let down):
            guard right.isFinite, down.isFinite else { return [] }
            let dx = Self.whole(&self.right, adding: right)
            let dy = Self.whole(&self.down, adding: down)
            guard let message = try? InputMessage.pointerMovement(dx: dx, dy: dy) else { return [] }
            record(.relative(dx, dy))
            return [message]
        case .place(let x, let y):
            guard x.isFinite, y.isFinite else { return [] }
            // The last pixel on each side is where 1 is.
            let column = Int((min(max(x, 0), 1) * Double(width - 1)).rounded())
            let row = Int((min(max(y, 0), 1) * Double(height - 1)).rounded())
            guard let message = try? InputMessage.pointerPosition(x: column, y: row, width: width, height: height)
            else { return [] }
            record(.absolute(column, row))
            return [message]
        case .button(let button, let pressed):
            record(.button(button, pressed))
            return [.button(MouseButton(button), pressed: pressed)]
        // The Mac scrolls up or to the right for a positive amount, which
        // moves what is under the pointer down or to the left.
        case .scroll(let right, let down):
            return scrolling.scroll(points: -right, along: .horizontal)
                + scrolling.scroll(points: down, along: .vertical)
        case .scrollNotches(let right, let down):
            return scrolling.scroll(notches: -right, along: .horizontal)
                + scrolling.scroll(notches: down, along: .vertical)
        }
    }

    /// Adds `amount` to `kept`, and returns the whole points in it, at most
    /// what one message holds. Keeps the part of a point that is left.
    static func whole(_ kept: inout Double, adding amount: Double) -> Int16 {
        let sum = kept + amount
        let whole = sum.rounded(.towardZero)
        guard let points = Int16(exactly: whole) else {
            // More than a message holds: the rest is dropped.
            kept = 0
            return sum < 0 ? Int16.min : Int16.max
        }
        kept = sum - whole
        return points
    }
}

extension MouseButton {
    /// The Mac's button that `button` is.
    init(_ button: PointerButton) {
        switch button {
        case .primary: self = .left
        case .secondary: self = .right
        case .middle: self = .middle
        case .back: self = .back
        case .forward: self = .forward
        }
    }
}
