import CoreGraphics

/// How a view that draws the picture whole is enlarged about its middle and
/// then moved, so that the picture is where a pinch has it.
struct DesktopMagnification: Equatable, Sendable {
    /// The picture as it is drawn: whole.
    static let none = DesktopMagnification(scale: 1, offset: .zero)

    let scale: CGFloat
    let offset: CGSize
}

/// Where the Mac's picture is in the space that shows it, whole or pinched
/// larger (section 4.4).
///
/// At first the picture is whole, as `PictureFit` fits it. A pinch makes it
/// larger, up to four times, and then only part of it shows. It never
/// leaves a gap beside it that it could cover.
struct DesktopViewport: Equatable, Sendable {
    /// The most a pinch enlarges the picture.
    static let mostZoom: CGFloat = 4

    /// The size of the Mac's picture. Only its shape matters here.
    let picture: CGSize
    /// The size of the space, in points.
    private(set) var space: CGSize
    /// How many times larger the picture is than when it is whole: from 1
    /// to `mostZoom`.
    private(set) var zoom: CGFloat = 1
    /// The place in the picture that is at the middle of the space.
    private(set) var middle = PicturePlace(x: 0.5, y: 0.5)

    init(picture: CGSize, in space: CGSize) {
        self.picture = picture
        self.space = space
    }

    /// The size the picture has when it is whole, or nil if the picture or
    /// the space has no size.
    private var whole: CGSize? {
        PictureFit(picture: picture, in: space).frame?.size
    }

    /// The picture's frame, in the space's points from its top left, which
    /// is larger than the space where the picture is pinched. Nil if the
    /// picture or the space has no size.
    var frame: CGRect? {
        guard let whole else { return nil }
        let size = CGSize(width: whole.width * zoom, height: whole.height * zoom)
        return CGRect(x: space.width / 2 - middle.x * size.width, y: space.height / 2 - middle.y * size.height,
                      width: size.width, height: size.height)
    }

    /// Whether the whole desktop shows.
    var showsAll: Bool { zoom == 1 }

    /// What puts a picture drawn whole in this space at `frame`.
    var magnification: DesktopMagnification {
        guard let whole, !showsAll else { return .none }
        return DesktopMagnification(scale: zoom,
                                    offset: CGSize(width: (0.5 - middle.x) * whole.width * zoom,
                                                   height: (0.5 - middle.y) * whole.height * zoom))
    }

    /// The place in the picture under `point`, or nil where the space shows
    /// black. The picture's edges are in the picture.
    func place(at point: CGPoint) -> PicturePlace? {
        guard let frame, point.x.isFinite, point.y.isFinite,
              (frame.minX...frame.maxX).contains(point.x), (frame.minY...frame.maxY).contains(point.y) else {
            return nil
        }
        return Self.place(of: point, in: frame)
    }

    /// The place in the picture nearest to `point`: the one under it, or
    /// the one on the picture's edge beside it.
    func nearestPlace(to point: CGPoint) -> PicturePlace? {
        guard let frame, point.x.isFinite, point.y.isFinite else { return nil }
        return Self.place(of: point, in: frame)
    }

    /// The part of the picture that shows, in the space's points: all of it
    /// unless it is pinched. Nil if the picture or the space has no size.
    var visible: CGRect? {
        frame?.intersection(CGRect(origin: .zero, size: space))
    }

    /// The place in the picture nearest to `point` that shows. Unlike a
    /// finger, a mouse may be past the edge of the space, where a pinched
    /// picture goes on out of sight.
    func nearestVisiblePlace(to point: CGPoint) -> PicturePlace? {
        guard let visible, point.x.isFinite, point.y.isFinite else { return nil }
        return nearestPlace(to: CGPoint(x: min(max(point.x, visible.minX), visible.maxX),
                                        y: min(max(point.y, visible.minY), visible.maxY)))
    }

    /// Whether the picture shows at `point`. Its edges are in the picture.
    func shows(at point: CGPoint) -> Bool {
        guard let visible else { return false }
        return point.x >= visible.minX && point.x <= visible.maxX && point.y >= visible.minY && point.y <= visible.maxY
    }

    /// Where `place` is in the space, which may be out of sight.
    func point(of place: PicturePlace) -> CGPoint? {
        frame.map { CGPoint(x: $0.minX + place.x * $0.width, y: $0.minY + place.y * $0.height) }
    }

    private static func place(of point: CGPoint, in frame: CGRect) -> PicturePlace {
        PicturePlace(x: min(max((point.x - frame.minX) / frame.width, 0), 1),
                     y: min(max((point.y - frame.minY) / frame.height, 0), 1))
    }

    /// Shows the whole desktop again.
    mutating func showAll() {
        zoom = 1
        settle()
    }

    /// The space has another size, as when the device turns, the window is
    /// resized or the keyboard comes up. What was in the middle stays
    /// there, as far as the picture's edges allow.
    mutating func resize(to space: CGSize) {
        self.space = space
        settle()
    }

    /// A pinch: makes the picture `scale` times larger, keeping what was
    /// under `anchor` under it, and then moves it by `shift` points. The
    /// picture is never smaller than whole or more than `mostZoom` times
    /// larger.
    mutating func pinch(by scale: CGFloat, about anchor: CGPoint, shift: CGVector = .zero) {
        guard scale.isFinite, scale > 0, anchor.x.isFinite, anchor.y.isFinite, shift.dx.isFinite, shift.dy.isFinite,
              let before = frame else { return }
        // What is under the anchor, which may be past the picture's edge.
        let held = CGPoint(x: (anchor.x - before.minX) / before.width, y: (anchor.y - before.minY) / before.height)
        zoom = min(max(zoom * scale, 1), Self.mostZoom)
        guard let size = frame?.size else { return }
        let target = CGPoint(x: anchor.x + shift.dx, y: anchor.y + shift.dy)
        middle = PicturePlace(x: held.x - (target.x - space.width / 2) / size.width,
                              y: held.y - (target.y - space.height / 2) / size.height)
        settle()
    }

    /// Moves the picture the least that brings `place` into sight, `margin`
    /// points or more from the space's edges where the space has room for
    /// that. The whole desktop never moves.
    mutating func bringIntoSight(_ place: PicturePlace, margin: CGFloat) {
        guard let frame, let point = point(of: place), point.x.isFinite, point.y.isFinite else { return }
        let inset = CGSize(width: min(max(margin, 0), space.width / 2), height: min(max(margin, 0), space.height / 2))
        let dx = Self.shift(bringing: point.x, between: inset.width, and: space.width - inset.width)
        let dy = Self.shift(bringing: point.y, between: inset.height, and: space.height - inset.height)
        guard dx != 0 || dy != 0 else { return }
        middle = PicturePlace(x: middle.x - dx / frame.width, y: middle.y - dy / frame.height)
        settle()
    }

    /// How far to move something at `position` so that it lies between
    /// `low` and `high`.
    private static func shift(bringing position: CGFloat, between low: CGFloat, and high: CGFloat) -> CGFloat {
        if position < low { return low - position }
        if position > high { return high - position }
        return 0
    }

    /// Keeps the picture in the middle along a side where it is no longer
    /// than the space, and against the space's edges where it is longer.
    private mutating func settle() {
        guard let whole else { return }
        middle = PicturePlace(x: Self.settled(middle.x, picture: whole.width * zoom, space: space.width),
                              y: Self.settled(middle.y, picture: whole.height * zoom, space: space.height))
    }

    private static func settled(_ middle: Double, picture: CGFloat, space: CGFloat) -> Double {
        // Half the space, as a part of the picture's length.
        let half = space / (2 * picture)
        guard half < 0.5, middle.isFinite else { return 0.5 }
        return min(max(middle, half), 1 - half)
    }
}
