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
