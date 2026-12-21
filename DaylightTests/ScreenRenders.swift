import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// Where `ScreenRenders` writes, when asked to run.
private let renderFolder = ProcessInfo.processInfo.environment["DAYLIGHT_RENDER_DIR"]
    .map { URL(filePath: $0, directoryHint: .isDirectory) }

/// The scenarios to render: those named in DAYLIGHT_RENDER_SCENARIOS,
/// separated by commas, or all of them.
private let renderedScenarios: [Scenario] = {
    let names = ProcessInfo.processInfo.environment["DAYLIGHT_RENDER_SCENARIOS"]?.split(separator: ",").map(String.init)
    return Scenario.allCases.filter { $0 != .demo && (names?.contains($0.rawValue) ?? true) }
}()

/// Renders each scenario's screens to PNG files, in light and dark and at
/// a large text size, for comparing with the canvas board by board. It
/// checks nothing, so it runs only when asked, with the folder to write to
/// and, optionally, the scenarios to render:
///
///     TEST_RUNNER_DAYLIGHT_RENDER_DIR=/path/to/folder \
///     TEST_RUNNER_DAYLIGHT_RENDER_SCENARIOS=macFound,away xcodebuild test … \
///         -only-testing:DaylightTests/ScreenRenders
@MainActor
@Suite(.serialized, .enabled(if: renderFolder != nil))
struct ScreenRenders {
    enum Variant: String, CaseIterable, Sendable {
        case light
        case dark
        case largeText = "large-text"
    }

    @Test(arguments: renderedScenarios, Variant.allCases)
    func render(_ scenario: Scenario, _ variant: Variant) async throws {
        let folder = try #require(renderFolder)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        // Each screen starts upright. On iPhone the desktop turns itself.
        await turnUpright(scene)
        let (model, ready) = scenario.prepare()
        await ready.value

        let window = UIWindow(windowScene: scene)
        // Outside the app's SwiftUI scene, the phase would read as
        // background, which ends a connection.
        let root = RootView(model: model, navigation: scenario.makeNavigation())
        let host = UIHostingController(rootView: root.environment(\.scenePhase, .active))
        window.rootViewController = host
        window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
        if variant == .largeText {
            // On the window, so screens presented over the root get it too.
            window.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        }
        window.makeKeyAndVisible()
        // Follows the keyboard from now on.
        let keyboard = host.view.keyboardLayoutGuide
        defer {
            window.isHidden = true
            // The desktop holds landscape; the next screen may not.
            OrientationLock.shared.release()
        }
        // Long enough for SwiftUI to present covers and alerts, and for the
        // desktop to turn. Not a test: nothing waits on this but the picture.
        try await Task.sleep(for: .seconds(1.5))

        // With the windows over it, which show the keyboard's accessory.
        let windowsAbove = scene.windows.filter { !$0.isHidden && $0.windowLevel > window.windowLevel }
            .sorted { $0.windowLevel < $1.windowLevel }
        let keyboardFrame = upKeyboard(keyboard, in: host.view, of: window)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.frame, afterScreenUpdates: true)
            if let keyboardFrame {
                drawKeyboardStandIn(in: keyboardFrame, traits: window.traitCollection)
            }
            for each in windowsAbove {
                each.drawHierarchy(in: each.frame, afterScreenUpdates: true)
            }
        }
        let png = try #require(image.pngData())
        try png.write(to: folder.appending(path: "\(scenario.rawValue)-\(variant.rawValue).png"))
    }

    /// Where the keyboard is in `window`, if it's up: across the window's
    /// width at its bottom, and taller than the bottom of the safe area,
    /// which the guide follows while it's down. A frame left from before
    /// the screen turned fits none of that.
    private func upKeyboard(_ keyboard: UIKeyboardLayoutGuide, in view: UIView, of window: UIWindow) -> CGRect? {
        let frame = view.convert(keyboard.layoutFrame, to: window)
        let isUp = abs(frame.width - window.bounds.width) < 1 && abs(frame.maxY - window.bounds.maxY) < 1
            && frame.height > view.safeAreaInsets.bottom + 1
        return isUp ? frame : nil
    }

    /// iOS draws the keyboard in another process, so a render can't show
    /// it. This marks where it is, in the keyboard's grey.
    private func drawKeyboardStandIn(in frame: CGRect, traits: UITraitCollection) {
        UIColor.systemGray4.resolvedColor(with: traits).setFill()
        UIRectFill(frame)
        let label = NSAttributedString(string: "Keyboard", attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits),
            .foregroundColor: UIColor.secondaryLabel.resolvedColor(with: traits),
        ])
        let size = label.size()
        label.draw(at: CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    /// Turns the scene upright, if it isn't, and waits up to two seconds
    /// for it to finish.
    private func turnUpright(_ scene: UIWindowScene) async {
        guard scene.effectiveGeometry.interfaceOrientation != .portrait else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        for _ in 0..<40 where scene.effectiveGeometry.interfaceOrientation != .portrait {
            try? await Task.sleep(for: .milliseconds(50))
        }
        try? await Task.sleep(for: .milliseconds(500))
    }
}
