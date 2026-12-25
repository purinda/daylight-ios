import SwiftUI
import UIKit

/// What takes the touches on the desktop, and on iPad the mouse over it
/// (section 4.4). It lies over the Mac's picture, in the same space, and
/// can show a cursor independently of video frames.
struct DesktopTouchSurface: UIViewRepresentable {
    let pointing: DesktopPointing
    /// The size of the Mac's picture.
    let picture: CGSize
    let mode: PointerMode
    /// Whether a mouse or trackpad joined to this device works the Mac, as
    /// on iPad.
    let takesMouse: Bool
    /// Where the iPad hides its own arrow, as `pointing` says.
    let arrowHidesIn: CGRect?

    func makeUIView(context: Context) -> TouchSurfaceView {
        TouchSurfaceView(takesMouse: takesMouse)
    }

    func updateUIView(_ view: TouchSurfaceView, context: Context) {
        view.pointing = pointing
        view.picture = picture
        view.mode = mode
        view.arrowHidesIn = arrowHidesIn
        // Told once SwiftUI has finished this update, as it may change how
        // the picture is drawn.
        view.setNeedsLayout()
    }

    static func dismantleUIView(_ view: TouchSurfaceView, coordinator: ()) {
        view.takenAway()
        if view.pointing?.cursorView === view.cursorView { view.pointing?.cursorView = nil }
        view.pointing = nil
    }
}

/// A clear view that tells `pointing` of the fingers on it and the mouse
/// over it, where they are in its own bounds, and of the size of those
/// bounds.
final class TouchSurfaceView: UIView {
    let cursorView = DesktopCursorView()
    var pointing: DesktopPointing? {
        didSet { pointing?.cursorView = cursorView }
    }
    /// The size of the Mac's picture.
    var picture = CGSize.zero
    var mode = PointerMode.trackpad
    private let takesMouse: Bool
    /// The mouse's touches that are down: one while any of its buttons is,
    /// unless iOS makes one for each.
    private var mouseTouches: Set<Int> = []
    /// What tells of a mouse besides its touches. None on iPhone.
    private var mouseGestures: [UIGestureRecognizer] = []
    /// Where the iPad hides its own arrow. Nil is nowhere.
    var arrowHidesIn: CGRect? {
        // iOS asks again only when the mouse moves, unless told to.
        didSet { if arrowHidesIn != oldValue { arrow?.invalidate() } }
    }
    private var arrow: UIPointerInteraction?

    init(frame: CGRect = .zero, takesMouse: Bool) {
        self.takesMouse = takesMouse
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        addSubview(cursorView)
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
        if window == nil { takenAway() }
    }

    /// This view goes. Fingers and buttons that are down never come up on
    /// it.
    fileprivate func takenAway() {
        mouseTouches = []
        pointing?.touchesCancelled()
        pointing?.mouseCancelled()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        mouseBegan(touches, with: event)
        let fingers = Self.fingers(in: touches)
        guard let time = fingers.last?.timestamp else { return }
        pointing?.touchesBegan(fingers.map { (Self.id(of: $0), $0.location(in: self)) }, time: time)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        mouseMoved(touches, with: event)
        let fingers = Self.fingers(in: touches)
        guard let time = fingers.last?.timestamp else { return }
        // Fingers that move at the same moment are told of together.
        let points = Dictionary(fingers.map { (Self.id(of: $0), $0.location(in: self)) }) { _, latest in latest }
        pointing?.touchesMoved(points, time: time)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        mouseEnded(touches, with: event)
        let fingers = Self.fingers(in: touches)
        guard let time = fingers.last?.timestamp else { return }
        pointing?.touchesEnded(fingers.map(Self.id), time: time)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        mouseCancelled(touches)
        guard !Self.fingers(in: touches).isEmpty else { return }
        pointing?.touchesCancelled()
    }

    // MARK: A mouse

    private func takeMouse() {
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered))
        // A pencil held over the screen isn't a mouse. Apple doesn't say
        // which type a mouse that hovers has, so the rest are let through.
        let hovering: [UITouch.TouchType] = [.direct, .indirect, .indirectPointer]
        hover.allowedTouchTypes = hovering.map { $0.rawValue as NSNumber }
        let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrolled))
        // A wheel's scrolls and a trackpad's.
        scroll.allowedScrollTypesMask = .all
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        mouseGestures = [hover, scroll, pinch]
        for gesture in mouseGestures {
            // The touches are this view's, whatever these make of them.
            gesture.cancelsTouchesInView = false
            gesture.delegate = self
            addGestureRecognizer(gesture)
        }
        // Without this, the iPad's arrow shows over the picture along with
        // the Mac's pointer. Nothing else depends on it.
        let arrow = UIPointerInteraction(delegate: self)
        addInteraction(arrow)
        self.arrow = arrow
    }

    /// The mouse moved with no button down, or stopped doing so.
    @objc func hovered(_ hover: UIHoverGestureRecognizer) {
        let point = hover.location(in: self)
        switch hover.state {
        case .began, .changed:
            pointing?.mouseMoved(to: point)
        case .ended, .cancelled:
            // The mouse is still over this view if iOS ends this as a button
            // goes down.
            if !isInFront(at: point) { pointing?.mouseLeft(at: point) }
        default:
            break
        }
    }

    /// The mouse's wheel turned, or two fingers moved on the trackpad. iOS
    /// tells of both in points, the way round that Settings says.
    @objc func scrolled(_ scroll: UIPanGestureRecognizer) {
        let point = scroll.location(in: self), movement = scroll.translation(in: self)
        scroll.setTranslation(.zero, in: self)
        switch scroll.state {
        case .began:
            pointing?.mouseScrollBegan()
        case .changed, .ended:
            break
        default:
            return
        }
        if isInFront(at: point) { pointing?.mouseScrolled(by: movement, at: point) }
    }

    /// Two fingers closed or parted on the trackpad.
    @objc func pinched(_ pinch: UIPinchGestureRecognizer) {
        let point = pinch.location(in: self), scale = pinch.scale
        pinch.scale = 1
        switch pinch.state {
        case .began:
            guard isInFront(at: point) else { return }
            pointing?.mousePinchBegan(at: point)
            pointing?.mousePinched(by: scale, at: point)
        case .changed:
            pointing?.mousePinched(by: scale, at: point)
        default:
            pointing?.mousePinchEnded()
        }
    }

    /// The mouse makes a touch when a button goes down, which ends when the
    /// last comes up. The event says which buttons are down.
    private func mouseBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let mouse = mouse(in: touches)
        guard let touch = mouse.last else { return }
        mouseTouches.formUnion(mouse.map(Self.id))
        // A mouse that says nothing of its buttons clicks, as in any app.
        pointing?.mousePressed(Self.buttons(in: event) ?? [.primary], at: touch.location(in: self))
    }

    private func mouseMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = mouse(in: touches).last else { return }
        pointing?.mouseDragged(to: touch.location(in: self), buttons: Self.buttons(in: event))
    }

    private func mouseEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let mouse = mouse(in: touches)
        guard let touch = mouse.last else { return }
        mouseTouches.subtract(mouse.map(Self.id))
        if mouseTouches.isEmpty {
            pointing?.mouseReleased(at: touch.location(in: self))
        } else {
            pointing?.mouseDragged(to: touch.location(in: self), buttons: Self.buttons(in: event))
        }
    }

    private func mouseCancelled(_ touches: Set<UITouch>) {
        guard !mouse(in: touches).isEmpty else { return }
        mouseTouches = []
        pointing?.mouseCancelled()
    }

    /// The mouse's touches among `touches`, the latest last. None where a
    /// mouse doesn't work the Mac.
    private func mouse(in touches: Set<UITouch>) -> [UITouch] {
        guard takesMouse else { return [] }
        return touches.filter { $0.type == .indirectPointer }.sorted { $0.timestamp < $1.timestamp }
    }

    /// The buttons `event` says are down, or nil if it says of none.
    private static func buttons(in event: UIEvent?) -> Set<PointerButton>? {
        guard let mask = event?.buttonMask, !mask.isEmpty else { return nil }
        let buttons: [(UIEvent.ButtonMask, PointerButton)] = [(.primary, .primary), (.secondary, .secondary),
                                                              (.button(3), .middle), (.button(4), .back),
                                                              (.button(5), .forward)]
        return Set(buttons.filter { mask.contains($0.0) }.map(\.1))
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

    /// A number for a touch that is the same from when it begins until it
    /// ends.
    private static func id(of touch: UITouch) -> Int {
        ObjectIdentifier(touch).hashValue
    }
}

extension TouchSurfaceView: UIGestureRecognizerDelegate {
    /// A mouse's gestures are given no touches: `pointing` is told of those
    /// itself. What a wheel, a trackpad or a mouse that hovers does isn't a
    /// touch, and iOS doesn't ask about it here.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        gesture is UIHoverGestureRecognizer || !mouseGestures.contains(gesture)
    }

    /// A mouse moves while it scrolls or pinches. Its gestures go on
    /// together and with whatever else watches it move, such as what hides
    /// the arrow, and leave every other gesture as it is.
    func gestureRecognizer(_ gesture: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        mouseGestures.contains(gesture) && (mouseGestures.contains(other) || other is UIHoverGestureRecognizer)
    }
}

extension TouchSurfaceView: UIPointerInteractionDelegate {
    /// Where the arrow has a look of its own. Nil leaves it as it is.
    func pointerInteraction(_ interaction: UIPointerInteraction, regionFor request: UIPointerRegionRequest,
                            defaultRegion: UIPointerRegion) -> UIPointerRegion? {
        guard let arrowHidesIn, arrowHidesIn.contains(request.location) else { return nil }
        return UIPointerRegion(rect: arrowHidesIn)
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        .hidden()
    }
}
