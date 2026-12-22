import CoreVideo
import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// A colour in a made-up picture, or at a point of the screen.
struct Shade: Hashable, Sendable, CustomStringConvertible {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    static let black = Shade(red: 0, green: 0, blue: 0)
    static let red = Shade(red: 255, green: 0, blue: 0)
    static let green = Shade(red: 0, green: 255, blue: 0)
    static let blue = Shade(red: 0, green: 0, blue: 255)
    static let white = Shade(red: 255, green: 255, blue: 255)
    /// The four a quartered picture has, from its top left across and
    /// then down.
    static let quarters = [red, green, blue, white]

    var description: String { "(\(red), \(green), \(blue))" }

    /// Whether `other` is this colour as near as a screen shows it.
    func isNear(_ other: Shade) -> Bool {
        abs(Int(red) - Int(other.red)) <= 40 && abs(Int(green) - Int(other.green)) <= 40
            && abs(Int(blue) - Int(other.blue)) <= 40
    }
}

struct NoPicture: Error {}

/// A made-up picture of four quarters, coloured `quarters` from its top left
/// across and then down, so that a test can tell which way up it is drawn
/// and where each of its corners went. It is held as a decoder's pictures
/// are, where the screen can show it without a copy.
func madeUpPicture(width: Int, height: Int, quarters: [Shade] = Shade.quarters) throws -> CVPixelBuffer {
    var made: CVPixelBuffer?
    let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &made)
    guard let pixels = made, quarters.count == 4 else { throw NoPicture() }
    CVPixelBufferLockBaseAddress(pixels, [])
    defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
    guard let base = CVPixelBufferGetBaseAddress(pixels) else { throw NoPicture() }
    let bytes = base.assumingMemoryBound(to: UInt8.self)
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixels)
    for y in 0..<height {
        for x in 0..<width {
            let shade = quarters[(y < height / 2 ? 0 : 2) + (x < width / 2 ? 0 : 1)]
            let pixel = bytes + y * bytesPerRow + x * 4
            pixel[0] = shade.blue
            pixel[1] = shade.green
            pixel[2] = shade.red
            pixel[3] = 255
        }
    }
    return pixels
}

/// A made-up picture of one colour.
func madeUpPicture(width: Int, height: Int, shade: Shade) throws -> CVPixelBuffer {
    try madeUpPicture(width: width, height: height, quarters: [shade, shade, shade, shade])
}

/// What a window shows now, a pixel for each of its points.
@MainActor
struct Screenshot {
    private let pixels: [UInt8]
    private let width: Int
    private let height: Int

    init(of window: UIWindow) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        width = Int(window.bounds.width)
        height = Int(window.bounds.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        if let drawn = image.cgImage {
            let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(drawn, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        self.pixels = pixels
    }

    /// The colour at `point`, in the window's points from its top left.
    func shade(at point: CGPoint) -> Shade {
        let x = min(max(Int(point.x), 0), width - 1)
        let y = min(max(Int(point.y), 0), height - 1)
        let first = (y * width + x) * 4
        return Shade(red: pixels[first], green: pixels[first + 1], blue: pixels[first + 2])
    }

    /// The picture as a PNG, to keep.
    static func png(of window: UIWindow) -> Data {
        UIGraphicsImageRenderer(bounds: window.bounds).pngData { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }
}

extension UIView {
    /// The view that shows a desktop's pictures, if this view or one in it
    /// is one.
    var pictureHost: PictureHostView? {
        if let host = self as? PictureHostView { return host }
        return subviews.lazy.compactMap(\.pictureHost).first
    }
}

/// A window of a test's own at the screen's top left, `size` points, that
/// shows `root` over all of it, as the desktop screen shows its backdrop.
@MainActor
func window(showing root: some View, size: CGSize) throws -> (UIWindow, UIHostingController<AnyView>) {
    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: size)
    let screen = UIHostingController(rootView: AnyView(root.ignoresSafeArea()))
    window.rootViewController = screen
    window.isHidden = false
    return (window, screen)
}

struct NeverHappened: Error {}

/// Waits for `happened`, as for the system to draw a picture it was given.
/// The system doesn't say when it has, so this looks again every few
/// milliseconds, and gives up after ten seconds.
@MainActor
func until(_ happened: @MainActor () -> Bool) async throws {
    let limit = ContinuousClock.now + .seconds(10)
    while !happened() {
        guard ContinuousClock.now < limit else { throw NeverHappened() }
        try await Task.sleep(for: .milliseconds(5))
    }
}
