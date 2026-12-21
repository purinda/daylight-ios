// Makes the iOS app icon from the Mac app's icon, without redrawing it.
//
// The Mac icon is a rounded square with transparent margins and corners,
// and iOS needs an opaque, full-bleed square. This takes the largest
// image in the input, finds the largest centred square of fully opaque
// pixels inside the rounded shape, and scales that crop to 1024 × 1024
// with no alpha channel.
//
// Usage: swift scripts/app-icon.swift <Daylight.icns> <AppIcon.png>

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: swift app-icon.swift <Daylight.icns> <AppIcon.png>\n".utf8))
    exit(64)
}
let input = URL(fileURLWithPath: arguments[1])
let output = URL(fileURLWithPath: arguments[2])
let side = 1024

guard let source = CGImageSourceCreateWithURL(input as CFURL, nil) else { fatalError("Can't read \(input.path)") }
let images = (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
guard let image = images.max(by: { $0.width < $1.width }), image.width == image.height else {
    fatalError("Expected a square icon in \(input.path)")
}

let size = image.width
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
guard let reader = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                             space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("Can't read the icon's pixels")
}
reader.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
let pixels = reader.data!.assumingMemoryBound(to: UInt8.self)

func opaque(_ x: Int, _ y: Int) -> Bool { pixels[(y * size + x) * 4 + 3] == 255 }

/// Whether every pixel on the edge of the centred square of side `2 * half` is opaque.
func edgeIsOpaque(_ half: Int) -> Bool {
    let low = size / 2 - half, high = size / 2 + half - 1
    guard low >= 0, high < size else { return false }
    return (low...high).allSatisfy { opaque($0, low) && opaque($0, high) && opaque(low, $0) && opaque(high, $0) }
}

// The shape is convex and centred, so the square grows until an edge leaves it.
var half = 1
while edgeIsOpaque(half + 1) { half += 1 }
let crop = CGRect(x: size / 2 - half, y: size / 2 - half, width: 2 * half, height: 2 * half)
guard let cropped = image.cropping(to: crop) else { fatalError("Can't crop the icon") }

guard let writer = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                             space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    fatalError("Can't draw the app icon")
}
writer.interpolationQuality = .high
writer.draw(cropped, in: CGRect(x: 0, y: 0, width: side, height: side))
guard let icon = writer.makeImage(),
      let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Can't write \(output.path)")
}
CGImageDestinationAddImage(destination, icon, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Can't write \(output.path)") }
print("Cropped \(Int(crop.width)) × \(Int(crop.height)) at (\(Int(crop.minX)), \(Int(crop.minY))) of \(size) × \(size), scaled to \(side) × \(side), opaque")
