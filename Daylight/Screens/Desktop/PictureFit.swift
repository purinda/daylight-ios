import CoreGraphics

/// A place in a desktop's picture: `x` runs from 0 at its left edge to 1 at
/// its right, and `y` from 0 at its top to 1 at its bottom.
struct PicturePlace: Hashable, Sendable {
    let x: Double
    let y: Double
}

/// Where a desktop's picture sits in the space that shows it: whole, never
/// stretched, and in the middle, with black beside or above and below it
/// where the two differ in shape.
///
/// The picture view draws the picture there, and touches and the pointer
/// use the same fit to tell which place in the picture they are over.
struct PictureFit: Equatable, Sendable {
    /// The picture's frame, in the space's points from its top left. Nil if
    /// the picture or the space has no size.
    let frame: CGRect?

    /// The fit of a picture of `picture`'s shape in a space of `space`'s
    /// size. Only the picture's shape matters, so its size may be in pixels.
    init(picture: CGSize, in space: CGSize) {
        guard picture.width > 0, picture.height > 0, space.width > 0, space.height > 0,
              picture.width.isFinite, picture.height.isFinite, space.width.isFinite, space.height.isFinite else {
            frame = nil
            return
        }
        let scale = min(space.width / picture.width, space.height / picture.height)
        let size = CGSize(width: picture.width * scale, height: picture.height * scale)
        frame = CGRect(x: (space.width - size.width) / 2, y: (space.height - size.height) / 2,
                       width: size.width, height: size.height)
    }

    /// The place in the picture under `point`, which is in the space's
    /// points from its top left. The picture's edges are in the picture.
    /// Nil where the space shows black.
    func place(at point: CGPoint) -> PicturePlace? {
        guard let frame, point.x.isFinite, point.y.isFinite,
              (frame.minX...frame.maxX).contains(point.x), (frame.minY...frame.maxY).contains(point.y) else {
            return nil
        }
        // A point on the picture's edge is at 0 or 1, whatever rounding
        // makes of the division.
        return PicturePlace(x: min(max((point.x - frame.minX) / frame.width, 0), 1),
                            y: min(max((point.y - frame.minY) / frame.height, 0), 1))
    }
}
