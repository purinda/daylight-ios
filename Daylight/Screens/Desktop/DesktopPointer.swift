import CoreGraphics
import Foundation

/// Turns touches on the desktop, and a mouse over it, into what the Mac's
/// pointer does and where the picture is (section 4.4). Touches do what
/// Touch Controls says for each pointer mode; `DesktopMouse` says what a
/// mouse does.
///
/// In Trackpad mode the screen is a trackpad: where a finger is means
/// nothing, only how it moves. The Mac moves its own pointer by what the
/// finger sends, stops it at the edges of its display, and clicks and
/// scrolls wherever it then is. In Touch mode a finger acts where it is.
///
/// A pinched view follows the pointer in Trackpad mode, by where the Mac
/// says it is. A computer that doesn't say has no pinch in that mode, as the
/// pointer could go out of sight there.
///
/// It is told of every touch and of the time, and gives back what to send
/// the Mac, in order. It never leaves a button down: one goes up when its
/// finger lifts, when another finger joins it, when touches are cancelled
/// and when it is told to let go. A finger that comes down ends what the
/// mouse was doing, and a mouse button what fingers were.
struct DesktopPointer: Sendable {
    /// How long and how far a touch goes before it means something else.
    struct Limits: Sendable {
        /// A finger that has gone less far than this hasn't moved.
        var slop: CGFloat = 10
        /// A finger that lifts sooner than this, without moving, tapped. In
        /// Touch mode one that stays this long holds.
        var hold: TimeInterval = 0.5
        /// A touch that begins this soon after a tap goes on from it, as in
        /// "double-tap and hold".
        var doubleTap: TimeInterval = 0.3
        /// How long such a touch stays before its button goes down. A
        /// second finger within this makes a two-finger tap of it.
        var press: TimeInterval = 0.15
        /// How far two fingers part or close before they pinch.
        var pinch: CGFloat = 12
        /// How many of the Mac's points its pointer moves for each point a
        /// slow finger moves in Trackpad mode. A quick finger moves it up
        /// to three times as far (`gain`), so a quick stroke across an
        /// iPhone, some 870 points, crosses a desktop 1920 points wide.
        var travel = 1.0
        /// How near the edges of its space a pinched view lets the pointer
        /// come in Trackpad mode, where there is more of the desktop beyond
        /// them. It is clear of an iPhone's camera and rounded corners.
        var margin: CGFloat = 64
    }

    /// What the Mac has been told of where its pointer is.
    enum Placement: Equatable, Sendable {
        /// Nothing yet.
        case unknown
        /// Trackpad mode started it in the middle of the Mac's display,
        /// and has moved it from there since.
        case trackpad
        /// A finger in Touch mode put it at this place in the picture.
        case placed(PicturePlace)
        /// A mouse put it at this place in the picture.
        case mouse(PicturePlace)
    }

    private struct Touch: Sendable {
        let id: Int
        let start: CGPoint
        let began: TimeInterval
        var last: CGPoint
        var lastTime: TimeInterval
    }

    private enum Gesture: Sendable {
        case none
        /// One finger that hasn't moved. `followsTap` if it began soon
        /// after a tap in Trackpad mode.
        case resting(Touch, followsTap: Bool)
        /// One finger that moves the pointer.
        case moving(Touch)
        /// Two fingers that haven't yet scrolled or pinched.
        case two(Touch, Touch)
        case scrolling(Touch, Touch)
        case pinching(Touch, Touch)
        /// Nothing more until every finger has lifted.
        case spent
    }

    let limits: Limits
    private(set) var mode: PointerMode
    /// Where the picture is.
    private(set) var viewport: DesktopViewport
    /// What the Mac has been told of where its pointer is.
    private(set) var placement = Placement.unknown
    /// Where the Mac last said its pointer is, or nil if it hasn't said.
    private(set) var reported: ReportedPointer?
    /// The button that a finger holds down on the Mac.
    private(set) var held: PointerButton?
    /// The mouse or trackpad joined to this device.
    private(set) var mouse = DesktopMouse()
    private var gesture = Gesture.none
    /// The fingers on the screen.
    private var down: Set<Int> = []
    /// When the last tap of one finger ended, in Trackpad mode.
    private var lastTap: TimeInterval?

    init(mode: PointerMode, viewport: DesktopViewport, limits: Limits = Limits()) {
        self.mode = mode
        self.viewport = viewport
        self.limits = limits
    }

    // MARK: The desktop

    /// The pointer mode changed. Whatever is held is let go of. Nothing on
    /// the Mac moves until a finger next does something.
    mutating func switchMode(to mode: PointerMode) -> [PointerInput] {
        guard mode != self.mode else { return [] }
        self.mode = mode
        // A view left pinched in Trackpad mode could neither be pinched back
        // nor follow the pointer if the Mac doesn't say where that is.
        if mode == .trackpad, reported == nil { viewport.showAll() }
        followPointer()
        return letGo()
    }

    /// The space that shows the desktop has another size.
    mutating func resize(to space: CGSize) {
        viewport.resize(to: space)
        followPointer()
    }

    /// The Mac says where its pointer is.
    mutating func pointerReported(_ pointer: ReportedPointer) {
        reported = pointer
        followPointer()
    }

    /// In Trackpad mode, moves a pinched view the least that has the Mac's
    /// pointer in sight. The view stays where it is for a mouse, which has
    /// the pointer in sight already, and while the pointer is on a display
    /// that the picture doesn't show.
    private mutating func followPointer() {
        guard mode == .trackpad, !mouse.isFollowed, case .shown(let place)? = reported else { return }
        viewport.bringIntoSight(place, margin: limits.margin)
    }

    // MARK: Touches

    /// A finger came down.
    mutating func touchBegan(_ id: Int, at point: CGPoint, time: TimeInterval) -> [PointerInput] {
        var sent = mouse.letGo() + timePassed(time)
        down.insert(id)
        let touch = Touch(id: id, start: point, began: time, last: point, lastTime: time)
        switch gesture {
        case .none:
            let followsTap = mode == .trackpad && lastTap.map { time - $0 <= limits.doubleTap } ?? false
            gesture = .resting(touch, followsTap: followsTap)
        case .resting(let first, _), .moving(let first):
            if held != nil {
                // A drag ends when another finger joins it.
                sent += release()
                gesture = .spent
            } else {
                // What the two do together is measured from where the first
                // is now, however far it has come.
                gesture = .two(Touch(id: first.id, start: first.last, began: first.began, last: first.last,
                                     lastTime: time), touch)
            }
        case .two, .scrolling, .pinching, .spent:
            gesture = .spent
        }
        lastTap = nil
        return sent
    }

    /// A finger moved.
    mutating func touchMoved(_ id: Int, to point: CGPoint, time: TimeInterval) -> [PointerInput] {
        touchesMoved([id: point], time: time)
    }

    /// Fingers moved, to these points. Those that moved at the same moment
    /// are told of together, so that two fingers moving as one are never
    /// taken for two that part.
    mutating func touchesMoved(_ points: [Int: CGPoint], time: TimeInterval) -> [PointerInput] {
        var sent = timePassed(time)
        switch gesture {
        case .resting(var touch, let followsTap):
            guard let point = points[touch.id] else { break }
            let distance = Self.distance(point, touch.start)
            guard distance > limits.slop else {
                touch.last = point
                touch.lastTime = time
                gesture = .resting(touch, followsTap: followsTap)
                break
            }
            guard mode == .trackpad else {
                // A finger that slides in Touch mode does nothing.
                gesture = .spent
                break
            }
            if followsTap {
                if held == nil { sent += press(.primary, at: point) ?? [] }
            } else {
                // Start at the edge of the tap radius. Waiting for the next
                // sample would discard however far this one went past it.
                let edge = CGPoint(x: touch.start.x + (point.x - touch.start.x) / distance * limits.slop,
                                   y: touch.start.y + (point.y - touch.start.y) / distance * limits.slop)
                sent += move(from: touch, to: point, time: time, relativeTo: edge)
            }
            touch.last = point
            touch.lastTime = time
            gesture = .moving(touch)
        case .moving(var touch):
            guard let point = points[touch.id] else { break }
            sent += move(from: touch, to: point, time: time)
            touch.last = point
            touch.lastTime = time
            gesture = .moving(touch)
        case .two(var first, var second):
            guard Self.move(&first, &second, to: points) else { break }
            let parted = abs(Self.distance(first.last, second.last) - Self.distance(first.start, second.start))
            let travelled = Self.distance(Self.middle(first.last, second.last), Self.middle(first.start, second.start))
            if parted > limits.pinch, parted >= travelled {
                gesture = .pinching(first, second)
            } else if travelled > limits.slop {
                // What is under the pointer scrolls, so in Touch mode the
                // pointer goes under the fingers first.
                guard let aimed = aim(at: Self.middle(first.start, second.start)) else {
                    gesture = .spent
                    break
                }
                sent += aimed
                gesture = .scrolling(first, second)
            } else {
                gesture = .two(first, second)
            }
        case .scrolling(var first, var second):
            let before = Self.middle(first.last, second.last)
            guard Self.move(&first, &second, to: points) else { break }
            let after = Self.middle(first.last, second.last)
            if after != before { sent.append(.scroll(right: after.x - before.x, down: after.y - before.y)) }
            gesture = .scrolling(first, second)
        case .pinching(var first, var second):
            let before = (middle: Self.middle(first.last, second.last), apart: Self.distance(first.last, second.last))
            guard Self.move(&first, &second, to: points) else { break }
            let after = (middle: Self.middle(first.last, second.last), apart: Self.distance(first.last, second.last))
            pinch(by: before.apart > 0 ? after.apart / before.apart : 1, from: before.middle, to: after.middle)
            gesture = .pinching(first, second)
        case .none, .spent:
            break
        }
        return sent
    }

    /// Moves either of two fingers that `points` has a point for. False if
    /// it has one for neither.
    private static func move(_ first: inout Touch, _ second: inout Touch, to points: [Int: CGPoint]) -> Bool {
        let one = points[first.id], other = points[second.id]
        if let one { first.last = one }
        if let other { second.last = other }
        return one != nil || other != nil
    }

    /// A finger lifted.
    mutating func touchEnded(_ id: Int, time: TimeInterval) -> [PointerInput] {
        var sent = timePassed(time)
        down.remove(id)
        switch gesture {
        case .resting(let touch, let followsTap) where touch.id == id:
            let wasQuick = time - touch.began < limits.hold
            if held != nil {
                sent += release()
            } else if followsTap || wasQuick {
                sent += click(.primary, at: touch.start)
            }
            lastTap = mode == .trackpad && wasQuick ? time : nil
            gesture = .none
        case .moving(let touch) where touch.id == id:
            sent += release()
            gesture = .none
        case .two(let first, let second) where first.id == id || second.id == id:
            if time - min(first.began, second.began) < limits.hold {
                sent += click(.secondary, at: Self.middle(first.start, second.start))
            }
            gesture = down.isEmpty ? .none : .spent
        case .scrolling, .pinching, .spent:
            gesture = down.isEmpty ? .none : .spent
        case .none, .resting, .moving, .two:
            break
        }
        return sent
    }

    /// The system took every touch away, as for a gesture of its own.
    mutating func touchesCancelled() -> [PointerInput] {
        down = []
        gesture = .none
        lastTap = nil
        return release()
    }

    /// Lets go of whatever is held, and takes no more from the fingers and
    /// the mouse's buttons that are down: a sheet has opened, the app has
    /// left the front, or the desktop has closed.
    mutating func letGo() -> [PointerInput] {
        mouse.letGo() + fingersLetGo()
    }

    private mutating func fingersLetGo() -> [PointerInput] {
        gesture = down.isEmpty ? .none : .spent
        lastTap = nil
        return release()
    }

    // MARK: A mouse

    /// Where the iPad hides its own arrow: over the picture, for as long as
    /// the Mac's pointer is where the mouse is. Nil is nowhere, so that
    /// there is always one pointer to see.
    var arrowHidesIn: CGRect? {
        mouse.isFollowed ? viewport.visible : nil
    }

    /// The mouse moved to `point`, with none of its buttons down.
    mutating func mouseMoved(to point: CGPoint) -> [PointerInput] {
        // Fingers on the screen come first.
        guard down.isEmpty else { return [] }
        return sending(mouse.moved(to: point, over: viewport))
    }

    /// The mouse is no longer over the desktop but at `point`.
    mutating func mouseLeft(at point: CGPoint) -> [PointerInput] {
        sending(mouse.left(at: point, over: viewport))
    }

    /// A button of the mouse went down at `point`. `buttons` are all that
    /// are now down.
    mutating func mousePressed(_ buttons: Set<PointerButton>, at point: CGPoint) -> [PointerInput] {
        fingersLetGo() + sending(mouse.pressed(buttons, at: point, over: viewport))
    }

    /// The mouse moved to `point` with a button down, or another went down
    /// or came up. `buttons` are all that are now down, or nil if they are
    /// the same as before.
    mutating func mouseDragged(to point: CGPoint, buttons: Set<PointerButton>? = nil) -> [PointerInput] {
        sending(mouse.dragged(to: point, buttons: buttons, over: viewport))
    }

    /// The last of the mouse's buttons came up, at `point`.
    mutating func mouseReleased(at point: CGPoint) -> [PointerInput] {
        sending(mouse.released(at: point, over: viewport))
    }

    /// The mouse's wheel, or two fingers on its trackpad, began to scroll.
    mutating func mouseScrollBegan() {
        mouse.scrollBegan()
    }

    /// The mouse's scroll moves what is at `point` by `movement`.
    mutating func mouseScrolled(by movement: CGPoint, at point: CGPoint) -> [PointerInput] {
        guard down.isEmpty else { return [] }
        return sending(mouse.scrolled(by: movement, at: point, over: viewport))
    }

    /// Two fingers began to pinch on the trackpad, with the mouse at
    /// `point`.
    mutating func mousePinchBegan(at point: CGPoint) {
        guard down.isEmpty else { return }
        mouse.pinchBegan(at: point, over: viewport)
    }

    /// The pinch on the trackpad makes the picture `scale` times larger
    /// about the mouse, which is at `point`.
    mutating func mousePinched(by scale: CGFloat, at point: CGPoint) {
        guard mode == .touch, mouse.isPinching else { return }
        viewport.pinch(by: scale, about: point)
    }

    mutating func mousePinchEnded() {
        mouse.pinchEnded()
    }

    /// The system took the mouse away, buttons and all.
    mutating func mouseCancelled() -> [PointerInput] {
        mouse.cancelled()
    }

    /// What the mouse sends, without telling the Mac again to put its
    /// pointer where the mouse has it already.
    private mutating func sending(_ inputs: [PointerInput]) -> [PointerInput] {
        inputs.filter { input in
            guard case .place(let x, let y) = input else { return true }
            let before = placement
            placement = .mouse(PicturePlace(x: x, y: y))
            return placement != before
        }
    }

    // MARK: Time

    /// When to say what the time is, if no touch has by then: a finger
    /// that stays where it is means something once it has stayed that long.
    var deadline: TimeInterval? {
        guard case .resting(let touch, let followsTap) = gesture, held == nil else { return nil }
        switch mode {
        case .trackpad: return followsTap ? touch.began + limits.press : nil
        case .touch: return touch.began + limits.hold
        }
    }

    /// The time is `time`.
    mutating func timePassed(_ time: TimeInterval) -> [PointerInput] {
        guard let deadline, time >= deadline, case .resting(let touch, _) = gesture else { return [] }
        // Double-tap and hold in Trackpad mode, touch and hold in Touch
        // mode: the button goes down.
        guard let pressed = press(.primary, at: touch.last) else {
            gesture = .spent
            return []
        }
        if mode == .touch { gesture = .moving(touch) }
        return pressed
    }

    // MARK: What the gestures do

    /// One finger moved while it moves the pointer.
    private mutating func move(from touch: Touch, to point: CGPoint, time: TimeInterval,
                               relativeTo origin: CGPoint? = nil) -> [PointerInput] {
        switch mode {
        case .trackpad:
            // Use the actual samples for acceleration even on the first move.
            let elapsed = time - touch.lastTime
            let speed = elapsed > 0 ? Double(Self.distance(point, touch.last)) / elapsed : 0
            let scale = limits.travel * Self.gain(atSpeed: speed)
            let origin = origin ?? touch.last
            let delta = CGVector(dx: point.x - origin.x, dy: point.y - origin.y)
            guard delta.dx != 0 || delta.dy != 0 else { return [] }
            return start() + [.move(right: delta.dx * scale, down: delta.dy * scale)]
        case .touch:
            // The pointer stops at the picture's edge while it drags.
            guard let target = viewport.nearestPlace(to: point), placement != .placed(target) else { return [] }
            return [put(at: target)]
        }
    }

    /// Two fingers closed or parted, and their middle moved.
    private mutating func pinch(by scale: CGFloat, from before: CGPoint, to after: CGPoint) {
        switch mode {
        case .trackpad:
            // Where the fingers are means nothing here, so the picture grows
            // about the pointer, or about the middle of what shows while the
            // pointer is on another display.
            guard let reported else { return }
            var anchor = CGPoint(x: viewport.space.width / 2, y: viewport.space.height / 2)
            if case .shown(let place) = reported, let point = viewport.point(of: place) { anchor = point }
            viewport.pinch(by: scale, about: anchor)
            followPointer()
        case .touch:
            viewport.pinch(by: scale, about: before, shift: CGVector(dx: after.x - before.x, dy: after.y - before.y))
        }
    }

    /// What Trackpad mode sends before anything else: the middle of the
    /// desktop. The Mac counts the pointer's moves from the middle of its
    /// display, and takes no click or scroll until it has been told a
    /// place. The same again once a finger in Touch mode has put the
    /// pointer somewhere else, which may be on the black beside the Mac's
    /// display in its picture, where the Mac takes no click either.
    ///
    /// A finger goes on from where a mouse left the pointer, as the two are
    /// often used together.
    private mutating func start() -> [PointerInput] {
        defer { placement = .trackpad }
        return switch placement {
        case .trackpad, .mouse: []
        case .unknown, .placed: [.place(x: 0.5, y: 0.5)]
        }
    }

    /// Puts the Mac's pointer at `target`.
    private mutating func put(at target: PicturePlace) -> PointerInput {
        placement = .placed(target)
        return .place(x: target.x, y: target.y)
    }

    /// Has the Mac's pointer where a press or a scroll at `point` belongs:
    /// wherever it is in Trackpad mode, and under `point` in Touch mode.
    /// Nil where there is no picture to act on.
    private mutating func aim(at point: CGPoint) -> [PointerInput]? {
        switch mode {
        case .trackpad:
            return start()
        case .touch:
            return viewport.place(at: point).map { [put(at: $0)] }
        }
    }

    /// Presses `button` for a finger at `point`, or does nothing and gives
    /// nil where there is no picture to press.
    private mutating func press(_ button: PointerButton, at point: CGPoint) -> [PointerInput]? {
        guard let aimed = aim(at: point) else { return nil }
        held = button
        return aimed + [.button(button, pressed: true)]
    }

    /// Lets go of the button that is down, if one is.
    private mutating func release() -> [PointerInput] {
        guard let button = held else { return [] }
        held = nil
        return [.button(button, pressed: false)]
    }

    /// Clicks `button` for a finger at `point`, or does nothing where
    /// there is no picture to click.
    private mutating func click(_ button: PointerButton, at point: CGPoint) -> [PointerInput] {
        guard let aimed = aim(at: point) else { return [] }
        return aimed + [.button(button, pressed: true), .button(button, pressed: false)]
    }

    /// How many times as far the pointer goes in Trackpad mode for a
    /// finger moving at `speed` points a second: once while it is slow, for
    /// fine work, and up to three times when it is quick, to cross the
    /// desktop in one stroke.
    static func gain(atSpeed speed: Double) -> Double {
        let slow = 150.0, quick = 1500.0, most = 3.0
        guard speed.isFinite, speed > slow else { return 1 }
        return min(most, 1 + (most - 1) * (speed - slow) / (quick - slow))
    }

    private static func distance(_ one: CGPoint, _ other: CGPoint) -> CGFloat {
        hypot(one.x - other.x, one.y - other.y)
    }

    private static func middle(_ one: CGPoint, _ other: CGPoint) -> CGPoint {
        CGPoint(x: (one.x + other.x) / 2, y: (one.y + other.y) / 2)
    }
}
