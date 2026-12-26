import CoreGraphics
import DaylightMedia
import Foundation
import Observation

/// The touches on the open desktop, and the mouse over it (section 4.4). It
/// gives them to a `DesktopPointer`, sends the Mac what that answers, and
/// tells it the time when a finger has stayed where it is long enough to
/// mean something.
@MainActor
@Observable
final class DesktopPointing {
    /// How the screen enlarges and moves the desktop's picture, for where a
    /// pinch has it.
    private(set) var magnification = DesktopMagnification.none
    /// Where the iPad hides its own arrow, or nil for nowhere.
    private(set) var arrowHidesIn: CGRect?

    /// Sends the Mac what the pointer does.
    @ObservationIgnored var send: (PointerInput) -> Void = { _ in }
    /// What turns the touches into the pointer's doings, once the size of
    /// the desktop's picture and of its space are known.
    @ObservationIgnored private(set) var pointer: DesktopPointer?
    /// The pictures of the desktop whose pointer is followed.
    @ObservationIgnored private var followed: (any DesktopPictures)?
    @ObservationIgnored private var cursor: LocalCursor?
    @ObservationIgnored weak var cursorView: DesktopCursorView? {
        didSet { drawCursor() }
    }

    /// Where the computer last said its pointer is. It may say so before
    /// the size of the desktop's space is known.
    @ObservationIgnored private(set) var reported: ReportedPointer?
    /// Waits for a finger to have stayed long enough.
    @ObservationIgnored private(set) var timer: Task<Void, Never>?
    @ObservationIgnored private let now: @MainActor () -> TimeInterval
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void

    /// `now` tells the time as touches do: in seconds since the device
    /// started.
    init(now: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.now = now
        self.sleep = sleep
    }

    /// Has the computer that sends `pictures` say where its pointer is, for
    /// as long as its desktop is open. One that can't say changes nothing.
    /// Nil stops.
    func follow(_ pictures: (any DesktopPictures)?) {
        guard pictures !== followed else { return }
        followed?.followPointer(nil)
        (followed as? any CursorPictures)?.followCursor(nil)
        cursor = (pictures as? any CursorPictures)?.cursor
        followed = pictures
        drawCursor()
        reported = nil
        guard let pictures else { return }
        let newest = NewestPointer<ReportedPointer> { [weak self, weak pictures] place in
            // One of a desktop that has closed may still come.
            guard let self, let pictures, pictures === followed, cursor?.place == nil else { return }
            reported = place
            act { $0.pointerReported(place); return [] }
        }
        pictures.followPointer { newest.came($0) }
        if let direct = pictures as? any CursorPictures {
            let latest = NewestPointer<DesktopCursor> { [weak self, weak pictures] report in
                guard let self, let pictures, pictures === followed else { return }
                cursor?.received(report)
                updateCursor()
            }
            direct.followCursor { latest.came($0) }
        }
    }

    /// The desktop shows a picture of `picture`'s size in a space of
    /// `space`'s size, with touches in `mode`. Nothing is sent for that:
    /// nothing on the Mac moves until someone touches the screen.
    func show(picture: CGSize, in space: CGSize, mode: PointerMode) {
        guard let pointer, pointer.viewport.picture == picture else {
            // Another desktop, or the first.
            letGo()
            var pointer = DesktopPointer(mode: mode, viewport: DesktopViewport(picture: picture, in: space))
            if let reported { pointer.pointerReported(reported) }
            self.pointer = pointer
            settle()
            return
        }
        if pointer.viewport.space != space { act { $0.resize(to: space); return [] } }
        if pointer.mode != mode { act { $0.switchMode(to: mode) } }
    }

    /// Fingers came down, at `time` as touches tell it.
    func touchesBegan(_ touches: [(id: Int, point: CGPoint)], time: TimeInterval) {
        act { pointer in touches.flatMap { pointer.touchBegan($0.id, at: $0.point, time: time) } }
    }

    /// Fingers moved, to these points.
    func touchesMoved(_ points: [Int: CGPoint], time: TimeInterval) {
        act { $0.touchesMoved(points, time: time) }
    }

    /// Fingers lifted.
    func touchesEnded(_ ids: [Int], time: TimeInterval) {
        act { pointer in ids.flatMap { pointer.touchEnded($0, time: time) } }
    }

    /// The system took the touches away, or the view that took them went.
    func touchesCancelled() {
        act { $0.touchesCancelled() }
    }

    /// The mouse moved to `point`, with none of its buttons down.
    func mouseMoved(to point: CGPoint) {
        act { $0.mouseMoved(to: point) }
    }

    /// The mouse is no longer over the desktop but at `point`.
    func mouseLeft(at point: CGPoint) {
        act { $0.mouseLeft(at: point) }
    }

    /// A button of the mouse went down at `point`. `buttons` are all that
    /// are now down.
    func mousePressed(_ buttons: Set<PointerButton>, at point: CGPoint) {
        act { $0.mousePressed(buttons, at: point) }
    }

    /// The mouse moved to `point` with a button down, or another went down
    /// or came up. `buttons` are all that are now down, or nil if they are
    /// the same as before.
    func mouseDragged(to point: CGPoint, buttons: Set<PointerButton>? = nil) {
        act { $0.mouseDragged(to: point, buttons: buttons) }
    }

    /// The last of the mouse's buttons came up, at `point`.
    func mouseReleased(at point: CGPoint) {
        act { $0.mouseReleased(at: point) }
    }

    /// The mouse's wheel, or two fingers on its trackpad, began to scroll.
    func mouseScrollBegan() {
        act { $0.mouseScrollBegan(); return [] }
    }

    /// The mouse's scroll moves what is at `point` by `movement`.
    func mouseScrolled(by movement: CGPoint, at point: CGPoint) {
        act { $0.mouseScrolled(by: movement, at: point) }
    }

    /// Two fingers began to pinch on the trackpad, with the mouse at
    /// `point`.
    func mousePinchBegan(at point: CGPoint) {
        act { $0.mousePinchBegan(at: point); return [] }
    }

    /// The pinch on the trackpad makes the picture `scale` times larger
    /// about the mouse, which is at `point`.
    func mousePinched(by scale: CGFloat, at point: CGPoint) {
        act { $0.mousePinched(by: scale, at: point); return [] }
    }

    func mousePinchEnded() {
        act { $0.mousePinchEnded(); return [] }
    }

    /// The system took the mouse away, or the view that it was over went.
    func mouseCancelled() {
        act { $0.mouseCancelled() }
    }

    /// Lets go of whatever is held: a sheet has opened or the app has left
    /// the front.
    func letGo() {
        act { $0.letGo() }
    }

    /// A new display can have a different shape in the same encoded frame.
    /// Start it at fit while retaining the session's pointer mode and updates.
    func resetViewport() {
        guard let current = pointer else { return }
        letGo()
        pointer = nil
        show(picture: current.viewport.picture, in: current.viewport.space, mode: current.mode)
    }

    /// The desktop has closed. Whatever was held is let go of, and nothing
    /// of it is kept for the next.
    func close() {
        follow(nil)
        letGo()
        pointer = nil
        settle()
    }

    /// Changes the pointer, sends what it answers and waits for its next
    /// deadline.
    private func act(_ change: (inout DesktopPointer) -> [PointerInput]) {
        guard var changed = pointer else { return }
        let sent = change(&changed)
        pointer = changed
        sent.forEach(send)
        updateCursor()
    }

    private func updateCursor() {
        if let place = cursor?.place, place != reported {
            reported = place
            pointer?.pointerReported(place)
        }
        settle()
    }

    private func drawCursor() {
        guard let viewport = pointer?.viewport, let shape = cursor?.shape,
              case .shown(let place) = cursor?.place, let point = viewport.point(of: place),
              viewport.shows(at: point) else {
            cursorView?.isHidden = true
            return
        }
        cursorView?.show(shape, at: point)
    }

    /// Shows where the picture now is and which pointer is to be seen, and
    /// waits until the pointer next has to be told the time.
    private func settle() {
        drawCursor()
        let magnification = pointer?.viewport.magnification ?? .none
        if magnification != self.magnification { self.magnification = magnification }
        let arrowHidesIn = pointer?.arrowHidesIn
        if arrowHidesIn != self.arrowHidesIn { self.arrowHidesIn = arrowHidesIn }

        timer?.cancel()
        timer = nil
        guard let deadline = pointer?.deadline else { return }
        let wait = max(deadline - now(), 0)
        timer = Task { [weak self, sleep] in
            do { try await sleep(.seconds(wait)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            // The wait was long enough, whatever the clock now says.
            act { $0.timePassed(max(self.now(), deadline)) }
        }
    }
}
