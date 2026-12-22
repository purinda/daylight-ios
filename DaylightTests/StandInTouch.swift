import UIKit

/// A made-up touch for a view's tests: a finger, or the pointer of a mouse
/// or trackpad, at a point in the view and at a time.
final class StandInTouch: UITouch {
    private let kind: UITouch.TouchType
    var point: CGPoint
    var time: TimeInterval

    init(_ kind: UITouch.TouchType = .direct, at point: CGPoint, time: TimeInterval) {
        self.kind = kind
        self.point = point
        self.time = time
        super.init()
    }

    override var type: UITouch.TouchType { kind }
    override var timestamp: TimeInterval { time }

    override func location(in view: UIView?) -> CGPoint { point }

    /// The same touch, moved to `point` at `time`.
    func moved(to point: CGPoint, time: TimeInterval) -> StandInTouch {
        self.point = point
        self.time = time
        return self
    }
}
