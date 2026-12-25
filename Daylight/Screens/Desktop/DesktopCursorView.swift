import DaylightMedia
import UIKit

/// A single, non-interactive layer above the video. Moving the hot spot
/// never waits for a decoded frame or triggers a SwiftUI layout pass.
final class DesktopCursorView: UIImageView {
    private(set) var shape: CursorShape?
    private(set) var hotSpot = CGPoint.zero

    init() {
        super.init(frame: .zero)
        isHidden = true
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("This view is made in code.")
    }

    func show(_ shape: CursorShape, at point: CGPoint) {
        if self.shape != shape {
            self.shape = shape
            let glyph = Self.glyph(shape)
            image = glyph.image
            hotSpot = glyph.hotSpot
            bounds.size = glyph.image.size
        }
        UIView.performWithoutAnimation {
            frame.origin = CGPoint(x: point.x - hotSpot.x, y: point.y - hotSpot.y)
            isHidden = false
        }
    }

    /// Outline the system symbol in white for contrast on a dark desktop.
    private static func glyph(_ shape: CursorShape) -> (image: UIImage, hotSpot: CGPoint) {
        let name: String? = switch shape {
        case .arrow, .iBeam: nil
        case .pointingHand: "hand.point.up.fill"
        case .crosshair: "plus"
        case .openHand: "hand.raised.fill"
        case .closedHand: "hand.raised.fist.fill"
        case .resizeHorizontal: "arrow.left.and.right"
        case .resizeVertical: "arrow.up.and.down"
        case .notAllowed: "nosign"
        }
        let config = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        let symbol = name.flatMap { UIImage(systemName: $0, withConfiguration: config) }
        let size = shape == .iBeam ? CGSize(width: 8, height: 18) : symbol?.size ?? CGSize(width: 14, height: 19)
        let extent = CGSize(width: size.width + 4, height: size.height + 4)
        let middle = CGPoint(x: extent.width / 2, y: extent.height / 2)
        var hotSpot = middle
        let image = UIGraphicsImageRenderer(size: extent).image { _ in
            if shape == .iBeam {
                let beam = UIBezierPath()
                for y in [2.0, 20.0] {
                    beam.move(to: CGPoint(x: 2, y: y))
                    beam.addLine(to: CGPoint(x: 10, y: y))
                }
                beam.move(to: CGPoint(x: middle.x, y: 2))
                beam.addLine(to: CGPoint(x: middle.x, y: 20))
                beam.lineCapStyle = .round
                beam.lineWidth = 3.5
                UIColor.white.setStroke()
                beam.stroke()
                beam.lineWidth = 1.5
                UIColor.black.setStroke()
                beam.stroke()
            } else if shape == .arrow || symbol == nil {
                let arrow = UIBezierPath()
                hotSpot = CGPoint(x: 2, y: 2)
                arrow.move(to: hotSpot)
                for (x, y) in [(0.0, 0.82), (0.29, 0.63), (0.51, 1.0), (0.72, 0.93),
                               (0.51, 0.55), (0.92, 0.54)] {
                    arrow.addLine(to: CGPoint(x: 2 + x * size.width, y: 2 + y * size.height))
                }
                arrow.close()
                arrow.lineWidth = 2.4
                arrow.lineJoinStyle = .round
                UIColor.white.setStroke()
                arrow.stroke()
                UIColor.black.setFill()
                arrow.fill()
            } else if let symbol {
                if shape == .pointingHand { hotSpot = CGPoint(x: 2 + size.width * 0.4, y: 2) }
                let outline = symbol.withTintColor(.white, renderingMode: .alwaysOriginal)
                for x in -1...1 {
                    for y in -1...1 {
                        outline.draw(at: CGPoint(x: x + 2, y: y + 2))
                    }
                }
                symbol.withTintColor(.black, renderingMode: .alwaysOriginal).draw(at: CGPoint(x: 2, y: 2))
            }
        }
        return (image, hotSpot)
    }
}
