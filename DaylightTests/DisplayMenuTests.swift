import CoreVideo
import DaylightMedia
import Testing
import UIKit
@testable import Daylight

@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct DisplayMenuTests {
    @Test(arguments: [320, 667, 852, 1_194])
    func switchWithinTheSameDesktop(_ width: Int) async throws {
        let source = DisplayStandIn()
        let pad = width == 320 || width == 1_194
        let size = CGSize(width: width, height: width == 1_194 ? 834 : 393)
        let (window, harness, chrome, session) = try await desktop(
            on: pad ? .iPad : .iPhone, pointerMode: pad ? .touch : .trackpad, pictures: source, size: size)
        defer { harness.model.disconnect(); window.isHidden = true }
        if width == 320 { window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge }
        let displays = try #require(harness.model.displays)
        try await until { window.spokenGroup("Desktop controls")?.elements.count == 6 }
        let bar = try #require(window.spokenGroup("Desktop controls"))
        #expect(bar.elements[3].name == "Display")
        #expect(window.bounds.insetBy(dx: -1, dy: 0).contains(bar.frame))
        let render = ProcessInfo.processInfo.environment["DAYLIGHT_DISPLAY_RENDER"]
        let saving = render != nil && width >= 852
        if saving { source.pictures.send(try wallpaper()) }
        func capture(_ state: String) async throws {
            guard saving, let render else { return }
            let device = pad ? "tablet" : "phone"
            let url = URL(filePath: render).appending(path: "actual-\(device)-\(state).png")
            try await Task.sleep(for: .milliseconds(200))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.5
            format.opaque = true
            let png = UIGraphicsImageRenderer(bounds: window.bounds, format: format).pngData { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try png.write(to: url)
        }
        #expect(bar.elements[3].press())
        try await until { window.spokenGroup("Display")?.elements.count == 2 }
        let menu = try #require(window.spokenGroup("Display"))
        #expect(menu.elements.map(\.name) == DisplayStandIn.both.map(\.title))
        #expect(window.bounds.insetBy(dx: -1, dy: 0).contains(menu.frame))
        try await capture("menu")
        #expect(menu.elements[1].press())
        try await until { displays.switching == 2 && !chrome.showsDisplays }
        #expect(displays.active == 1)
        try await capture("switching")
        source.push(.init(options: DisplayStandIn.both, active: 2))
        try await until { displays.active == 2 }
        try await capture("switched")
        #expect(session.isOpen && session.inputs.isEmpty && session.pointerInputs.isEmpty)
        chrome.openDisplays()
        source.push(.init(options: [DisplayStandIn.both[1]], active: 2))
        try await until { window.spokenGroup("Desktop controls")?.elements.count == 5 && !chrome.showsDisplays }
        #expect(displays.notice == .disconnected)
        #expect(session.isOpen)
    }

    @Test func menuReleasesHeldKeysAndWaitsForTheNewDesktopBeforeReadingMore() async throws {
        let source = DisplayStandIn()
        let (window, harness, chrome, session) = try await desktop(pictures: source)
        defer { harness.model.disconnect(); window.isHidden = true }
        let displays = try #require(harness.model.displays)
        try await until { displays.canChoose && window.first(KeyReadingView.self)?.isFirstResponder == true }
        let keyboard = try #require(window.first(KeyReadingView.self))
        keyboard.pressesBegan([StandInPress(.keyboardA)], with: nil)
        #expect(session.inputs.count == 1)
        chrome.openDisplays()
        try await until { !keyboard.isFirstResponder }
        #expect(session.inputs.last == .hardwareKey(usage: UIKeyboardHIDUsage.keyboardA.rawValue,
                                                   pressed: false, modifiers: []))
        chrome.closeDisplays()
        #expect(displays.choose(2))
        keyboard.pressesBegan([StandInPress(.keyboardB)], with: nil)
        #expect(session.inputs.count == 2)
        source.push(.init(options: DisplayStandIn.both, active: 2))
        try await until { keyboard.isFirstResponder }
        keyboard.pressesBegan([StandInPress(.keyboardC)], with: nil)
        #expect(session.inputs.count == 3)
    }

    /// Show the bundled sample art in the real picture view. Never use a
    /// connected computer or a user's desktop for a UI rendering.
    private func wallpaper() throws -> CVPixelBuffer {
        let image = try #require(UIImage(named: "AlpineDawn")?.cgImage)
        let width = 1_600, height = 900
        let buffer = try madeUpPicture(width: width, height: height, shade: .black)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let context = try #require(CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                             bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo:
                                                CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
