// Typeset the English (Australia) App Store screenshots around Daylight's
// own ScreenRenders captures. Run from the repository root. See docs/app-store.md.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let concepts = CommandLine.arguments.count == 3 && CommandLine.arguments.last == "--concepts"
guard CommandLine.arguments.count == 2 || concepts else {
    print("Usage: swift scripts/store-screens.swift <capture directory> [--concepts]")
    exit(64)
}
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let assets = URL(fileURLWithPath: "Daylight/Resources/Assets.xcassets", isDirectory: true)

func image(_ url: URL) -> NSImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let pixels = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        FileHandle.standardError.write(Data("Cannot read \(url.path)\n".utf8))
        exit(66)
    }
    return NSImage(cgImage: pixels, size: NSSize(width: pixels.width, height: pixels.height))
}

func colour(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

enum Feature: String {
    case desktop = "01-desktop"
    case gestures = "02-controls"
    case files = "02-files"
    case pairing = "03-pairing"
    case quality = "04-picture"
}

enum Display: String, CaseIterable {
    case phone = "iPhone"
    case medium = "iPhone-medium"
    case pad = "iPad"
}

struct Page {
    let display: Display
    let feature: Feature
    var pad: Bool { display == .pad }
    var device: String { pad ? "iPad" : "iPhone" }
    // The source captures use three pixels per design unit. Typeset both
    // iPhone sizes from the same source without resampling a finished JPEG.
    var width: CGFloat { pad ? 688 : 440 }
    var scale: CGFloat { display == .medium ? 1206 / width : 3 }
    var height: CGFloat { display == .medium ? 2622 / scale : sourceSize.height / 3 }
    var sourceSize: NSSize {
        pad ? NSSize(width: 2064, height: 2752) : NSSize(width: 1320, height: 2868)
    }
    var night: Bool { feature == .desktop || feature == .quality }
    var ink: NSColor { colour(night ? 0xfffaf1 : 0x0d3044) }
    var accent: NSColor { colour(night ? 0xffc98d : 0x116876) }

    func background() {
        let sky = night ? [0x08263c, 0x125367, 0xfc986c] : [0xfff8e9, 0xffdbaf, 0xff895d]
        let canvas = NSRect(x: 0, y: 0, width: width, height: height)
        NSGradient(colors: sky.map(colour))!.draw(in: canvas, angle: 90)
        // Sunset and overlapping ridges, like the Daylight icon.
        let right = feature == .desktop || feature == .pairing
        let sun = pad ? 232.0 : 162.0
        colour(0xffedb9).setFill()
        NSBezierPath(ovalIn: NSRect(x: (right ? width * 0.85 : width * 0.15) - sun / 2,
                                    y: height * 0.54 - sun / 2, width: sun, height: sun)).fill()
        for (level, fill) in [0x207e88, 0x0c394f, 0x08263c].enumerated() {
            let base = height * (0.62 + CGFloat(level) * 0.135)
            let start: CGFloat = (level.isMultiple(of: 2) == right) ? 0 : width
            let ridge = NSBezierPath()
            ridge.move(to: NSPoint(x: start, y: base + 75))
            ridge.curve(to: NSPoint(x: width - start, y: base - 66),
                        controlPoint1: NSPoint(x: start * 0.8 + width * 0.1, y: base + 105),
                        controlPoint2: NSPoint(x: width - start, y: base - 125))
            ridge.line(to: NSPoint(x: width - start, y: height))
            ridge.line(to: NSPoint(x: start, y: height))
            ridge.close()
            colour(fill).setFill()
            ridge.fill()
        }
    }

    func heading(_ first: String, _ second: String, _ caption: String, _ end: String) {
        let size: CGFloat = pad ? 72 : 53
        func line(_ content: String, _ y: CGFloat, _ points: CGFloat, _ weight: NSFont.Weight, _ tint: NSColor) {
            let string = NSAttributedString(string: content, attributes: [
                .font: NSFont.systemFont(ofSize: points, weight: weight),
                .foregroundColor: tint, .kern: points > 36 ? -points * 0.033 : 0
            ])
            let w = string.size().width
            precondition(w < width - 36, "Copy exceeds margins on \(device): \(content)")
            string.draw(at: NSPoint(x: (width - w) / 2, y: y))
        }
        let top: CGFloat = pad ? 71 : 91
        let body: CGFloat = pad ? 25 : 20
        let icon = image(assets.appending(path: "DaylightIcon.imageset/DaylightIcon.png"))
        icon.draw(in: NSRect(x: width / 2 - 17, y: top - 48, width: 34, height: 34),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        line(first, top, size, .bold, ink)
        line(second, top + size, size, .bold, accent)
        line(caption, top + size * 2.4 + 7, body, .medium, ink)
        line(end, top + size * 2.4 + 7 + body * 1.29, body, .medium, ink)
    }

    // Source coordinates are fractions of the original screenshot, from the
    // top left. Enlarge details without reflowing, stretching or recreating UI.
    func screen(_ name: String, y: CGFloat, span: CGFloat, radius: CGFloat,
                crop: NSRect = NSRect(x: 0, y: 0, width: 1, height: 1), bezel: CGFloat = 0) {
        let folder = root.appending(path: pad ? "Images-pad" : "Images-phone")
        let shot = image(folder.appending(path: name + ".png"))
        let landscape = !pad && (name.hasPrefix("desktop") || name.hasPrefix("touchControls"))
        let expected = sourceSize
        let actual = landscape ? NSSize(width: shot.size.height, height: shot.size.width) : shot.size
        guard actual == expected else {
            print("\(device) capture size mismatch for \(name). Expected \(expected) in portrait, got \(actual)")
            exit(65)
        }
        detail(shot, y: y, span: span, radius: radius, crop: crop, bezel: bezel)
    }

    func detail(_ shot: NSImage, y: CGFloat, span: CGFloat, radius: CGFloat, crop: NSRect, bezel: CGFloat = 0) {
        let src = NSRect(x: shot.size.width * crop.minX, y: shot.size.height * (1 - crop.maxY),
                         width: shot.size.width * crop.width, height: shot.size.height * crop.height)
        let box = NSRect(x: (width - span) / 2, y: y, width: span, height: span * src.height / src.width)
        let edge = box.insetBy(dx: -bezel, dy: -bezel)
        let frame = NSBezierPath(roundedRect: edge, xRadius: radius + bezel, yRadius: radius + bezel)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.38)
        shadow.shadowOffset = NSSize(width: 0, height: -9)
        shadow.shadowBlurRadius = 26
        shadow.set()
        colour(0x12181d).setFill()
        frame.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).addClip()
        shot.draw(in: box, from: src, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.42).setStroke()
        frame.lineWidth = 0.7
        frame.stroke()
    }

    // A touch indicator over the picture demonstrates a direct click.
    func tap(at point: NSPoint) {
        for (radius, opacity) in [(34.0, 0.12), (24.0, 0.28), (13.0, 0.92)] {
            let circle = NSBezierPath(ovalIn: NSRect(x: point.x - radius, y: point.y - radius,
                                                      width: radius * 2, height: radius * 2))
            NSColor.white.withAlphaComponent(opacity).setFill()
            circle.fill()
            NSColor.white.withAlphaComponent(0.75).setStroke()
            circle.lineWidth = 1.5
            circle.stroke()
        }
    }

    func draw() {
        background()
        switch feature {
        case .desktop:
            if concepts {
                heading("Your Mac", "on your \(device).", "Control your desktop from the", "next room or across the globe.")
            } else {
                heading("Your Mac", "on your \(device).", "Control your desktop over Wi-Fi", "from the next room.")
            }
            if pad {
                screen("desktop-light", y: 378, span: 546, radius: 25, bezel: 11)
            } else {
                screen("paired-dark", y: 339, span: 335, radius: 39,
                       crop: NSRect(x: 0, y: 0, width: 1, height: 0.424), bezel: 7)
                screen("desktop-light", y: 683, span: 389, radius: 23,
                       crop: NSRect(x: 0.072, y: 0, width: 0.856, height: 0.765), bezel: 6)
            }
        case .files:
            heading("Share files", "both ways.", "Send a spreadsheet to your Mac.", "Get a screenshot back.")
            let desktop = pad ? NSRect(x: 0.139, y: 0, width: 0.722, height: 0.34)
                              : NSRect(x: 0.225, y: 0, width: 0.55, height: 0.76)
            screen("desktop-light", y: pad ? 376 : 344, span: pad ? 536 : 375,
                   radius: 25, crop: desktop, bezel: 6)
            // Both devices use the same Files card. Isolate it from the
            // iPhone-specific sheet header and the neighbouring Clipboard.
            let sharing = image(root.appending(path: "Screens/sharing-light.png"))
            guard sharing.size == NSSize(width: 2622, height: 1206) else {
                print("The Files detail needs a landscape iPhone 18 Pro capture")
                exit(65)
            }
            detail(sharing, y: pad ? 555 : 532, span: pad ? 365 : 334, radius: 20,
                   crop: NSRect(x: 0.51, y: 0.352, width: 0.279, height: 0.534))
        case .gestures:
            heading("Two ways", "to click.", "Tap where you want to click or", "use your screen as a trackpad.")
            let desktop = pad ? NSRect(x: 0.119, y: 0, width: 0.762, height: 0.42)
                              : NSRect(x: 0.248, y: 0.002, width: 0.504, height: 0.768)
            let controls = pad ? NSRect(x: 0.222, y: 0.262, width: 0.556, height: 0.147)
                               : NSRect(x: 0.22, y: 0.05, width: 0.56, height: 0.479)
            screen("desktop-light", y: pad ? 380 : 355, span: pad ? 506 : 371,
                   radius: 23, crop: desktop, bezel: 6)
            tap(at: NSPoint(x: width / 2, y: pad ? 569 : 526))
            screen("touchControls-light", y: pad ? 679 : 666, span: pad ? 570 : 390,
                   radius: 22, crop: controls)
        case .pairing:
            heading("Pair once.", "Tap to return.", "Enter the PIN on your Mac.", "No account needed.")
            if pad {
                screen("macFound-light", y: 370, span: 546, radius: 19,
                       crop: NSRect(x: 0.18, y: 0.058, width: 0.64, height: 0.209))
                screen("pairPIN-dark", y: 641, span: 536, radius: 20,
                       crop: NSRect(x: 0.174, y: 0.02, width: 0.652, height: 0.201))
            } else {
                screen("macFound-light", y: 329, span: 333, radius: 33,
                       crop: NSRect(x: 0, y: 0, width: 1, height: 0.414), bezel: 6)
                screen("pairPIN-dark", y: 651, span: 377, radius: 31,
                       crop: NSRect(x: 0, y: 0.049, width: 1, height: 0.306))
            }
        case .quality:
            heading("Stream in", "up to 4K.", "Set the bitrate for each Mac", "or let Daylight choose it.")
            if pad {
                screen("macDetailManual-dark", y: 376, span: 495, radius: 17,
                       crop: NSRect(x: 0.222, y: 0.38, width: 0.556, height: 0.158))
                screen("pictureResolution-light", y: 588, span: 491, radius: 22,
                       crop: NSRect(x: 0.222, y: 0.263, width: 0.556, height: 0.247))
            } else {
                screen("macDetailManual-dark", y: 365, span: 365, radius: 19,
                       crop: NSRect(x: 0, y: 0.251, width: 1, height: 0.221))
                screen("pictureResolution-light", y: 572, span: 377, radius: 25,
                       crop: NSRect(x: 0, y: 0.068, width: 1, height: 0.37))
            }
        }
    }

    func render() throws {
        let folder = root.appending(path: concepts ? "MarketingConcepts" : "AppStoreScreenshots")
            .appending(path: display.rawValue)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: feature.rawValue + ".jpg")
        let context = CGContext(data: nil, width: Int((width * scale).rounded()), height: Int((height * scale).rounded()),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.translateBy(x: 0, y: height * scale)
        context.scaleBy(x: scale, y: -scale)
        context.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!,
                                    [kCGImageDestinationLossyCompressionQuality: 0.97] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        print(url.path)
    }
}

// Never include unshipped features in the current build's upload directory.
let pages: [Feature] = concepts ? [.desktop, .files] : [.desktop, .gestures, .pairing, .quality]
for display in Display.allCases {
    for feature in pages {
        try autoreleasepool { try Page(display: display, feature: feature).render() }
    }
}
