#if DEBUG
import UIKit

/// Synthetic desktop artwork for -scenario paired -sampleLastScreens YES.
/// Render in memory, without reading a session or populating a device cache.
extension LastScreens {
    func addExamples() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 960, height: 540)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let desktop = renderer.image { drawing in
            let context = drawing.cgContext
            UIImage(resource: .alpineDawn).draw(in: CGRect(origin: .zero, size: size))
            let panel = UIBezierPath(roundedRect: CGRect(x: 74, y: 53, width: 812, height: 428), cornerRadius: 15)
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: 6), blur: 23)
            UIColor(white: 0.95, alpha: 1).setFill()
            panel.fill()
            context.restoreGState()
            for (index, colour) in [UIColor.systemRed, .systemYellow, .systemGreen].enumerated() {
                context.setFillColor(colour.cgColor)
                context.fillEllipse(in: CGRect(x: 92 + index * 20, y: 70, width: 12, height: 12))
            }
            let dark = UIColor(red: 0.04, green: 0.22, blue: 0.27, alpha: 1)
            "Pacific Coast".draw(at: CGPoint(x: 427, y: 65),
                                 withAttributes: [.font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: dark])
            let slide = CGRect(x: 230, y: 109, width: 625, height: 349)
            for rect in [slide] + (0..<4).map({ CGRect(x: 97, y: 109 + 79 * $0, width: 110, height: 62) }) {
                UIImage(resource: .alpineDawn).draw(in: rect)
            }
            context.setFillColor(dark.withAlphaComponent(0.68).cgColor)
            context.fill(slide)
            "Pacific Coast".draw(at: CGPoint(x: 347, y: 225),
                                 withAttributes: [.font: UIFont(name: "Georgia", size: 65) ?? .systemFont(ofSize: 65),
                                                  .foregroundColor: UIColor.white])
            "A  S U M M E R  B Y  T H E  S E A".draw(at: CGPoint(x: 420, y: 315),
                                                       withAttributes: [.font: UIFont.systemFont(ofSize: 15),
                                                                        .foregroundColor: UIColor.white])
        }
        sample(desktop, for: SampleMacs.studioID)
        let editor = renderer.image { _ in
            UIImage(resource: .alpineDawn).draw(in: CGRect(origin: .zero, size: size))
            UIColor(white: 0.13, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 140, y: 42, width: 525, height: 455), cornerRadius: 14).fill()
            for (index, colour) in [UIColor.systemRed, .systemYellow, .systemGreen].enumerated() {
                colour.setFill()
                UIBezierPath(ovalIn: CGRect(x: 163 + 22 * index, y: 60, width: 13, height: 13)).fill()
            }
            "alpine.css".draw(at: CGPoint(x: 361, y: 55),
                              withAttributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.white])
            let lines = ["/* Alpine dawn */", ":root {", "  --sky: #ffad82;", "  --sun: #ffe196;",
                         "  --lake: #25838c;", "  --pine: #16494d;", "}", "", ".horizon {",
                         "  background: var(--sky);", "}"]
            for (index, line) in lines.enumerated() {
                line.draw(at: CGPoint(x: 183, y: 99 + 33 * index),
                          withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 21, weight: .regular),
                                           .foregroundColor: index == 0 ? UIColor.lightGray : UIColor.systemTeal])
            }
        }
        sample(editor, for: SampleMacs.airID)
        sample(editor, for: SampleMacs.linuxID)
    }
}
#endif
