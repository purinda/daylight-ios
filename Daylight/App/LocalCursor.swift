import CoreGraphics
import DaylightMedia

/// Only the direct transport can offer a separate cursor. Even then an
/// older host may leave it in the video and never send a cursor report.
protocol CursorPictures: DesktopPictures {
    var cursor: LocalCursor { get }
    func followCursor(_ take: (@Sendable (DesktopCursor) -> Void)?)
}

/// The whole points and pixels actually enqueued for the host, after the
/// input translator has accumulated sub-point movement.
enum CursorMotion {
    case relative(Int16, Int16)
    case absolute(Int, Int)
    case button(PointerButton, Bool)
}

@MainActor
final class LocalCursor {
    private struct Pending {
        let number: UInt32
        let motion: CursorMotion
    }

    private let picture: CGSize
    private var sent: UInt32 = 0
    private var acknowledged: UInt32 = 0
    private var pending: [Pending] = []
    private var held = Set<PointerButton>()
    private var dragging = Set<PointerButton>()
    private var report: DesktopCursor?
    private var display = CGSize.zero
    private var content = CGRect.zero
    private var point: CGPoint?
    private var droppedThrough: UInt32?
    #if DAYLIGHT_SESSION_DIAGNOSTICS
    /// Magnitude of a correction after replaying pending input. No positions leave the cursor.
    var observeCorrection: ((Double) -> Void)?
    #endif

    nonisolated init(picture: CGSize) {
        self.picture = picture
    }

    /// Nil means the host hasn't confirmed cursor-free video. A hidden
    /// cursor still supplies a position for the magnified viewport.
    var place: ReportedPointer? {
        guard report != nil else { return nil }
        guard let point else { return .elsewhere }
        return .shown(PicturePlace(x: (content.minX + point.x / display.width * content.width) / picture.width,
                                   y: (content.minY + point.y / display.height * content.height) / picture.height))
    }

    var shape: CursorShape? {
        guard let report, report.visible, point != nil else { return nil }
        return report.shape
    }

    func accepted(_ count: Int, motion: CursorMotion? = nil) {
        guard count > 0 else { return }
        sent &+= UInt32(truncatingIfNeeded: count)
        guard let motion else { return }
        // A legacy host never acknowledges. Bound memory even if reports
        // stop mid-session and resume from a fresh authoritative position.
        if pending.count == 256 {
            droppedThrough = pending.last?.number
            pending.removeAll(keepingCapacity: true)
        }
        pending.append(Pending(number: sent, motion: motion))
        if report != nil { apply(motion) }
    }

    func received(_ cursor: DesktopCursor) {
        let ack = cursor.acknowledgedInputs
        // Sequence numbers wrap. Reject both stale reports and a host
        // claiming to have applied inputs this session never sent.
        guard ack &- acknowledged <= sent &- acknowledged,
              cursor.displayWidth > 0, cursor.displayHeight > 0 else { return }
        let size = CGSize(width: cursor.displayWidth, height: cursor.displayHeight)
        guard let frame = PictureFit(picture: size, in: picture).frame,
              frame.width > 1, frame.height > 1 else { return }
        let distance = sent &- ack
        if let droppedThrough, sent &- droppedThrough < distance { return }
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        let predicted = point
        #endif
        droppedThrough = nil
        acknowledged = ack
        report = cursor
        display = size
        content = frame
        switch cursor.place {
        case .elsewhere: point = nil
        case .shown(let x, let y):
            // Keep the Mac's sub-point position when zooming. Only input
            // posted to the display is rounded to logical points.
            point = CGPoint(x: (x * picture.width - frame.minX) / frame.width * size.width,
                            y: (y * picture.height - frame.minY) / frame.height * size.height)
        }
        // Rebase only unacknowledged motion. An acknowledgement for an
        // earlier finger sample must never pull the pointer back to it.
        pending.removeAll { entry in
            guard sent &- entry.number >= distance else { return false }
            if case .button(let button, let down) = entry.motion {
                Self.set(button, down: down, in: &held)
            }
            return true
        }
        dragging = held
        for entry in pending { apply(entry.motion) }
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        if let predicted, let point {
            observeCorrection?(hypot(point.x - predicted.x, point.y - predicted.y))
        }
        #endif
    }

    private static func set(_ button: PointerButton, down: Bool, in buttons: inout Set<PointerButton>) {
        if down { buttons.insert(button) } else { buttons.remove(button) }
    }

    private func apply(_ motion: CursorMotion) {
        switch motion {
        case .button(let button, let down):
            Self.set(button, down: down, in: &dragging)
        case .relative(let dx, let dy):
            guard let point else { return }
            self.point = bounded(CGPoint(x: point.x + CGFloat(dx), y: point.y + CGFloat(dy)))
        case .absolute(let column, let row):
            // Match the Mac's inclusive pixel bounds and its letterbox
            // hit test. A held button can drag up to the display's edge.
            let x = CGFloat(column) - content.minX
            let y = CGFloat(row) - content.minY
            guard !dragging.isEmpty || (x >= -0.5 && y >= -0.5 &&
                x < content.width - 0.5 && y < content.height - 0.5) else { return }
            point = bounded(CGPoint(x: x * (display.width - 1) / (content.width - 1),
                                    y: y * (display.height - 1) / (content.height - 1)))
        }
    }

    private func bounded(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(0, point.x.rounded()), display.width - 1),
                y: min(max(0, point.y.rounded()), display.height - 1))
    }
}
