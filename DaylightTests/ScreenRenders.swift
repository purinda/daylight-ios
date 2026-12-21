import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// Where `ScreenRenders` writes, when asked to run.
private let renderFolder = ProcessInfo.processInfo.environment["DAYLIGHT_RENDER_DIR"]
    .map { URL(filePath: $0, directoryHint: .isDirectory) }

/// Renders each scenario's screens to PNG files, in light and dark and at
/// a large text size, for comparing with the canvas board by board. It
/// checks nothing, so it runs only when asked, with the folder to write to:
///
///     TEST_RUNNER_DAYLIGHT_RENDER_DIR=/path/to/folder xcodebuild test … \
///         -only-testing:DaylightTests/ScreenRenders
@MainActor
@Suite(.serialized, .enabled(if: renderFolder != nil))
struct ScreenRenders {
    enum Variant: String, CaseIterable, Sendable {
        case light
        case dark
        case largeText = "large-text"
    }

    @Test(arguments: Scenario.allCases.filter { $0 != .demo }, Variant.allCases)
    func render(_ scenario: Scenario, _ variant: Variant) async throws {
        let folder = try #require(renderFolder)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let (model, ready) = scenario.prepare()
        await ready.value

        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: RootView(model: model))
        window.rootViewController = host
        window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
        if variant == .largeText {
            host.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        }
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        // Long enough for SwiftUI to present covers and alerts. Not a test:
        // nothing waits on this but the picture.
        try await Task.sleep(for: .seconds(1.5))

        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try #require(image.pngData())
        try png.write(to: folder.appending(path: "\(scenario.rawValue)-\(variant.rawValue).png"))
    }
}
