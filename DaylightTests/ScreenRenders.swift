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
        defer {
            window.isHidden = true
            // The desktop holds landscape; the next screen may not.
            OrientationLock.shared.release()
        }
        // Long enough for SwiftUI to present covers and alerts, and for the
        // desktop to turn. Not a test: nothing waits on this but the picture.
        try await Task.sleep(for: .seconds(1.5))

        // With the windows over it, which show the keyboard's accessory.
        let windows = [window] + scene.windows.filter { !$0.isHidden && $0.windowLevel > window.windowLevel }
            .sorted { $0.windowLevel < $1.windowLevel }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            for each in windows {
                each.drawHierarchy(in: each.frame, afterScreenUpdates: true)
            }
        }
        let png = try #require(image.pngData())
        try png.write(to: folder.appending(path: "\(scenario.rawValue)-\(variant.rawValue).png"))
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
