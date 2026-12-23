import UIKit

/// A made-up movement of a mouse over a view, for the view's tests.
final class StandInHover: UIHoverGestureRecognizer {
    private let made: UIGestureRecognizer.State
    private let point: CGPoint

    init(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        made = state
        self.point = point
        super.init(target: nil, action: nil)
    }

    override var state: UIGestureRecognizer.State {
        get { made }
        set {}
    }

    override func location(in view: UIView?) -> CGPoint { point }
}

/// A made-up turn of a mouse's wheel, or two fingers' movement on a
/// trackpad, for the view's tests.
final class StandInScroll: UIPanGestureRecognizer {
    private let made: UIGestureRecognizer.State
    private let movement: CGPoint
    private let point: CGPoint

    init(_ state: UIGestureRecognizer.State, by movement: CGPoint, at point: CGPoint) {
        made = state
        self.movement = movement
        self.point = point
        super.init(target: nil, action: nil)
    }

    override var state: UIGestureRecognizer.State {
        get { made }
        set {}
    }

    override func translation(in view: UIView?) -> CGPoint { movement }
    override func location(in view: UIView?) -> CGPoint { point }
}

/// A made-up pinch on a trackpad, for the view's tests.
final class StandInPinch: UIPinchGestureRecognizer {
    private let made: UIGestureRecognizer.State
    private let point: CGPoint
    private var size: CGFloat

    init(_ state: UIGestureRecognizer.State, by scale: CGFloat, at point: CGPoint) {
        made = state
        size = scale
        self.point = point
        super.init(target: nil, action: nil)
    }

    override var state: UIGestureRecognizer.State {
        get { made }
        set {}
    }

    override var scale: CGFloat {
        get { size }
        set { size = newValue }
    }

    override func location(in view: UIView?) -> CGPoint { point }
}

/// A made-up question of where a pointer at `location` has a look of its
/// own, as iOS asks when the mouse moves.
final class StandInArrowRequest: UIPointerRegionRequest {
    private let made: CGPoint

    init(at location: CGPoint) {
        made = location
        super.init()
    }

    override var location: CGPoint { made }
}

/// A made-up event that says which of a mouse's buttons are down.
final class StandInEvent: UIEvent {
    private let made: UIEvent.ButtonMask

    init(_ buttons: UIEvent.ButtonMask) {
        made = buttons
        super.init()
    }

    override var buttonMask: UIEvent.ButtonMask { made }
}
