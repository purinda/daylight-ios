import SwiftUI
import UIKit

/// What takes the touches on the desktop, and on iPad the mouse over it
/// (section 4.4). It lies over the Mac's picture, in the same space, shows
/// nothing itself and tells `pointing` of them all.
struct DesktopTouchSurface: UIViewRepresentable {
    let pointing: DesktopPointing
    /// The size of the Mac's picture.
    let picture: CGSize
    let mode: PointerMode
    /// Whether a mouse or trackpad joined to this device works the Mac, as
    /// on iPad.
    let takesMouse: Bool

    func makeUIView(context: Context) -> TouchSurfaceView {
        TouchSurfaceView(takesMouse: takesMouse)
    }

    func updateUIView(_ view: TouchSurfaceView, context: Context) {
        view.pointing = pointing
        view.picture = picture
        view.mode = mode
        // Told once SwiftUI has finished this update, as it may change how
        // the picture is drawn.
        view.setNeedsLayout()
    }

    static func dismantleUIView(_ view: TouchSurfaceView, coordinator: ()) {
        view.pointing?.touchesCancelled()
        view.pointing = nil
    }
}

/// A clear view that tells `pointing` of the fingers on it and the mouse
/// over it, where they are in its own bounds, and of the size of those
/// bounds.
final class TouchSurfaceView: UIView {
    var pointing: DesktopPointing?
    /// The size of the Mac's picture.
    var picture = CGSize.zero
    var mode = PointerMode.trackpad

    init(frame: CGRect = .zero, takesMouse: Bool) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        if takesMouse { takeMouse() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("This view is made in code.")
    }

    /// Tells `pointing` what the desktop shows and how large its space is.
    func show() {
        pointing?.show(picture: picture, in: bounds.size, mode: mode)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        show()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Fingers that are down when the view goes never lift on it.
        if window == nil { pointing?.touchesCancelled() }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let fingers = Self.fingers(in: touches)
        guard let time = fingers.last?.timestamp else { return }
        pointing?.touchesBegan(fingers.map { (Self.id(of: $0), $0.location(in: self)) }, time: time)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let fingers = Self.fingers(in: touches)
        guard let time = fingers.last?.timestamp else { return }
        // Fingers that move at the same moment are told of together.
        let points = Dictionary(fingers.map { (Self.id(of: $0), $0.location(in: self)) }) { _, latest in latest }
        pointing?.touchesMoved(points, time: time)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let fingers = Self.fingers(in: touches)
        guard let time = fingers.last?.timestamp else { return }
        pointing?.touchesEnded(fingers.map(Self.id), time: time)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !Self.fingers(in: touches).isEmpty else { return }
        pointing?.touchesCancelled()
    }

    // MARK: A mouse

    /// The types of touch a mouse or trackpad makes. A pencil held over the
    /// screen isn't one.
    private static let mouse = [UITouch.TouchType.indirectPointer.rawValue as NSNumber]

    private func takeMouse() {
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered))
        hover.allowedTouchTypes = Self.mouse
        addGestureRecognizer(hover)
    }

    /// The mouse moved with no button down, or stopped doing so.
    @objc func hovered(_ hover: UIHoverGestureRecognizer) {
        let point = hover.location(in: self)
        switch hover.state {
        case .began, .changed:
            pointing?.mouseMoved(to: point)
        case .ended, .cancelled:
            // This may end because a button goes down, with the mouse still
            // over this view.
            if !isInFront(at: point) { pointing?.mouseLeft(at: point) }
        default:
            break
        }
    }

    /// Whether nothing, such as the toolbar or a sheet, lies over this view
    /// at `point`, which is in it.
    private func isInFront(at point: CGPoint) -> Bool {
        guard let window else { return false }
        return window.hitTest(convert(point, to: window), with: nil) === self
    }

    // MARK: Telling fingers apart

    /// The fingers among `touches`, the latest last. A pencil counts as a
    /// finger. A mouse or trackpad joined to the device doesn't: its
    /// pointer is not a touch.
    private static func fingers(in touches: Set<UITouch>) -> [UITouch] {
        touches.filter { $0.type == .direct || $0.type == .pencil }
            .sorted { $0.timestamp < $1.timestamp }
    }

    /// A number for a finger that is the same from when it comes down
    /// until it lifts.
    private static func id(of touch: UITouch) -> Int {
        ObjectIdentifier(touch).hashValue
    }
}
