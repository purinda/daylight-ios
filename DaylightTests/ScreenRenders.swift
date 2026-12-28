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

/// Whether to render the screens in place of Macs while Daylight can't
/// start.
private let rendersStart = ProcessInfo.processInfo.environment["DAYLIGHT_RENDER_SCENARIOS"]
    .map { $0.split(separator: ",").contains("start") } ?? true

/// Renders each scenario's screens to PNG files, in light and dark and at
/// a large text size, for comparing with the canvas board by board, with
/// the end of each that scrolls, and a few with as little room as a
/// 375-point iPhone has. It checks nothing, so it runs only when asked,
/// with the folder to write to and, optionally, the scenarios to render:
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
        let shown = try await show(scenario, variant)
        defer { shown.close() }
        let name = "\(scenario.rawValue)-\(variant.rawValue)"
        try shown.picture().write(to: folder.appending(path: "\(name).png"))
        if scenario == .firstRun || scenario == .setupGuide {
            try await renderInternetSetup(shown, folder: folder, name: name)
        }
        // Where the screen scrolls, as at large text sizes, its end too.
        if scrollToEnd(in: shown.window) {
            try await Task.sleep(for: .seconds(0.5))
            try shown.picture().write(to: folder.appending(path: "\(name)-end.png"))
        }
    }

    /// Opt in with TEST_RUNNER_DAYLIGHT_RENDER_TABLET_LAYOUT=1. These
    /// exercise a wide layout in the current simulator's window. Its
    /// system bars and display scale still belong to the running device.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DAYLIGHT_RENDER_TABLET_LAYOUT"] == "1"))
    func renderTabletLayout() async throws {
        let folder = try #require(renderFolder)
        let frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        for scenario in [Scenario.firstRun, .setupGuide, .paired, .macDetail] {
            let paired = scenario != .firstRun
            let model = Harness(device: .iPad, nearby: .found([SampleMacs.studio]),
                                pairs: paired ? [SampleMacs.pairedStudio, SampleMacs.pairedAir] : [],
                                seenWelcome: paired).model
            #if DEBUG
            if paired {
                model.lastScreens.addExamples()
                #expect(model.lastScreens.image(for: SampleMacs.studioID) != nil)
            }
            #endif
            let root = RootView(model: model, navigation: scenario.makeNavigation())
            let shown = try await show(root, .light, frame: frame, regularWidth: true)
            defer { shown.close() }
            #expect(shown.window.bounds.size == frame.size)
            #expect(shown.view.traitCollection.horizontalSizeClass == .regular)
            let name = "\(scenario.rawValue)-tablet-layout"
            try shown.picture().write(to: folder.appending(path: "\(name).png"))
            if scenario == .firstRun || scenario == .setupGuide {
                try await renderInternetSetup(shown, folder: folder, name: name)
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DAYLIGHT_RENDER_TABLET_LAYOUT"] == "1"))
    func renderTabletTransfers() async throws {
        let folder = try #require(renderFolder)
        let scenario = Scenario.sharingTransfers
        let (model, ready) = scenario.prepare(device: .iPad)
        await ready.value
        let root = RootView(model: model, navigation: scenario.makeNavigation())
        let frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        let shown = try await show(root, .light, frame: frame, regularWidth: true)
        defer { shown.close() }
        // The iPhone simulator turns the desktop to landscape even in
        // this iPad-sized window. A real iPad keeps its orientation.
        let expected = DeviceKind.current == .iPhone ? CGSize(width: frame.height, height: frame.width) : frame.size
        #expect(shown.window.bounds.size == expected)
        #expect(shown.view.traitCollection.horizontalSizeClass == .regular)
        try shown.picture().write(to: folder.appending(path: "sharingTransfers-tablet-layout.png"))
    }

    /// Select the other tab in the real screen, then restore the first for
    /// the existing end-of-scroll render.
    private func renderInternetSetup(_ shown: Shown, folder: URL, name: String) async throws {
        let picker = try #require(shown.window.setupPicker)
        picker.selectedSegmentIndex = 1
        picker.sendActions(for: .valueChanged)
        try await Task.sleep(for: .milliseconds(500))
        try shown.picture().write(to: folder.appending(path: "\(name)-internet.png"))
        if name.hasSuffix("-light") {
            let help = try #require(shown.window.spokenElements.first { $0.name == "Can’t connect?" })
            try #require(help.press())
            try await Task.sleep(for: .milliseconds(750))
            try shown.picture().write(to: folder.appending(path: "\(name)-internet-help.png"))
            let done = try #require(shown.window.spokenElements.first { $0.name == "Done" })
            try #require(done.press())
            try await Task.sleep(for: .milliseconds(500))
        }
        picker.selectedSegmentIndex = 0
        picker.sendActions(for: .valueChanged)
        try await Task.sleep(for: .milliseconds(500))
    }

    /// Let the same settings page show its ProMotion state on simulators
    /// whose display link only supports 60 Hz.
    @Test(arguments: renderedScenarios.filter { $0 == .macDetail || $0 == .macDetailManual }, Variant.allCases)
    func renderHighRefreshSettings(_ scenario: Scenario, _ variant: Variant) async throws {
        let folder = try #require(renderFolder)
        let (model, ready) = scenario.prepare()
        await ready.value
        let display = PictureDisplay(maximumFramesPerSecond: 120, lowPower: false, thermalState: .nominal)
        let root = RootView(model: model, navigation: scenario.makeNavigation())
            .environment(\.pictureDisplay, display)
        let shown = try await show(root, variant)
        defer { shown.close() }
        let name = "\(scenario.rawValue)-120-\(variant.rawValue)"
        try shown.picture().write(to: folder.appending(path: "\(name).png"))
    }

    /// What shows in place of Macs while Daylight can't start, with the
    /// alerts of Start Again.
    enum StartScreen: String, CaseIterable, Sendable {
        case notUnlocked, refused, damaged, startAgain, startAgainFailed, cannotMakeKey

        @MainActor var start: AppStart {
            switch self {
            case .notUnlocked: .failing(.notUnlocked)
            case .refused: .failing(.refused)
            case .damaged: .failing(.damaged)
            case .startAgain: .failing(.damaged, step: .asks)
            case .startAgainFailed: .failing(.damaged, step: .failed)
            case .cannotMakeKey: .failing(.cannotMakeKey)
            }
        }
    }

    /// Runs with every scenario, or when DAYLIGHT_RENDER_SCENARIOS names
    /// "start".
    @Test(.enabled(if: rendersStart), arguments: StartScreen.allCases, Variant.allCases)
    func renderStart(_ screen: StartScreen, _ variant: Variant) async throws {
        let folder = try #require(renderFolder)
        let shown = try await show(StartView(start: screen.start), variant)
        defer { shown.close() }
        let name = "start-\(screen.rawValue)-\(variant.rawValue)"
        try shown.picture().write(to: folder.appending(path: "\(name).png"))
        if scrollToEnd(in: shown.window) {
            try await Task.sleep(for: .seconds(0.5))
            try shown.picture().write(to: folder.appending(path: "\(name)-end.png"))
        }
    }

    /// A screen on a 375-point iPhone, the narrowest Daylight runs on.
    struct Narrow: Sendable, CustomTestStringConvertible {
        let scenario: Scenario
        let variant: Variant
        /// Scrolled to its end, where the bar at the top stays put.
        let scrolledToEnd: Bool

        var name: String { "\(scenario.rawValue)-375-\(variant.rawValue)\(scrolledToEnd ? "-end" : "")" }
        var testDescription: String { name }
    }

    /// Enter Address with the keyboard up, and Pair's steps at a large text
    /// size, with as much room as iPhone SE has: 375 points wide, and as
    /// tall between this iPhone's status bar and its keyboard or home
    /// indicator as SE is between its own.
    @Test(arguments: [
        Narrow(scenario: .enterAddress, variant: .light, scrolledToEnd: false),
        Narrow(scenario: .enterAddress, variant: .light, scrolledToEnd: true),
        Narrow(scenario: .enterAddress, variant: .largeText, scrolledToEnd: false),
        Narrow(scenario: .enterAddress, variant: .largeText, scrolledToEnd: true),
        Narrow(scenario: .pairStart, variant: .largeText, scrolledToEnd: true),
        Narrow(scenario: .pairPIN, variant: .largeText, scrolledToEnd: true),
    ].filter { renderedScenarios.contains($0.scenario) })
    func renderOnA375PointIPhone(_ narrow: Narrow) async throws {
        let folder = try #require(renderFolder)
        let screen = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene).screen.bounds
        // As wide as SE, then as tall as gives SE's room, which depends on
        // the keyboard this iPhone shows each time.
        var frame = CGRect(x: 0, y: 0, width: SE.width, height: screen.height)
        for attempt in 1...4 {
            let shown = try await show(narrow.scenario, narrow.variant, frame: frame)
            let keyboard = shown.keyboardFrame
            let room = SE.height - SE.statusBar - (keyboard == nil ? 0 : SE.keyboard)
            let roomHere = (keyboard?.minY ?? shown.safeArea.maxY) - shown.safeArea.minY
            if abs(roomHere - room) < 1 {
                defer { shown.close() }
                if narrow.scrolledToEnd {
                    scrollToEnd(in: shown.window)
                    try await Task.sleep(for: .seconds(0.5))
                }
                try shown.picture().write(to: folder.appending(path: "\(narrow.name).png"))
                return
            }
            shown.close()
            guard attempt < 4 else {
                Issue.record("\(narrow.name) has \(roomHere) points of room, not SE's \(room)")
                return
            }
            let height = frame.height + room - roomHere
            frame = CGRect(x: 0, y: screen.maxY - height, width: SE.width, height: height)
        }
    }

    /// Shows `scenario`'s screen in a window of its own, filling this
    /// iPhone's screen or `frame`, until it's closed.
    private func show(_ scenario: Scenario, _ variant: Variant, frame: CGRect? = nil) async throws -> Shown {
        let (model, ready) = scenario.prepare()
        await ready.value
        return try await show(RootView(model: model, navigation: scenario.makeNavigation()), variant, frame: frame)
    }

    /// Shows `root` in the same way.
    private func show(_ root: some View, _ variant: Variant, frame: CGRect? = nil,
                      regularWidth: Bool = false) async throws -> Shown {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        // Each screen starts upright. On iPhone the desktop turns itself.
        await turnUpright(scene)

        let window = UIWindow(windowScene: scene)
        if regularWidth { window.traitOverrides.horizontalSizeClass = .regular }
        if let frame {
            window.frame = frame
        }
        // Outside the app's SwiftUI scene, the phase would read as
        // background, which ends a connection.
        let host = UIHostingController(rootView: root.environment(\.scenePhase, .active))
        window.rootViewController = host
        window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
        if variant == .largeText {
            // On the window, so screens presented over the root get it too.
            window.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        }
        window.makeKeyAndVisible()
        var shown = Shown(scene: scene, window: window, view: host.view)
        // Long enough for SwiftUI to present covers and alerts, and for the
        // desktop to turn. Not a test: nothing waits on this but the picture.
        try await Task.sleep(for: .seconds(1.5))
        if variant == .largeText {
            // The keyboard's key row is in a window of the system's, which
            // takes its text size from the system rather than this window.
            shown.enlarged = shown.windowsAbove
            shown.enlarged.forEach { $0.traitOverrides.preferredContentSizeCategory = .accessibilityLarge }
            if !shown.enlarged.isEmpty {
                try await Task.sleep(for: .seconds(0.5))
            }
        }
        return shown
    }

    /// iPhone SE, the shortest 375-point iPhone: its screen, its status bar,
    /// and its keyboard with suggestions, in points.
    private enum SE {
        static let width: CGFloat = 375
        static let height: CGFloat = 667
        static let statusBar: CGFloat = 20
        static let keyboard: CGFloat = 260
    }

    /// Scrolls each scroll view in `view` that has more to show to its end,
    /// returning whether any had.
    @discardableResult
    private func scrollToEnd(in view: UIView) -> Bool {
        var scrolled = false
        if let scrollView = view as? UIScrollView {
            let end = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
            if end > scrollView.contentOffset.y + 1 {
                scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: end), animated: false)
                scrolled = true
            }
        }
        for subview in view.subviews where scrollToEnd(in: subview) {
            scrolled = true
        }
        return scrolled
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

/// A screen in a window of its own.
@MainActor
private struct Shown {
    let scene: UIWindowScene
    let window: UIWindow
    let view: UIView
    /// Follows the keyboard from when the screen is shown.
    private let keyboard: UIKeyboardLayoutGuide
    /// The windows over this one given its large text size.
    var enlarged: [UIWindow] = []

    init(scene: UIWindowScene, window: UIWindow, view: UIView) {
        self.scene = scene
        self.window = window
        self.view = view
        keyboard = view.keyboardLayoutGuide
    }

    /// The safe area of the screen on top, such as Pair over Macs, in the
    /// window's coordinates. It keeps clear of the status bar even where
    /// the window doesn't reach it.
    var safeArea: CGRect {
        var controller = window.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        let screen = controller?.view ?? view
        return screen.convert(screen.bounds.inset(by: screen.safeAreaInsets), to: window)
    }

    /// The windows over this one, such as the keyboard's, lowest first.
    var windowsAbove: [UIWindow] {
        scene.windows.filter { !$0.isHidden && $0.windowLevel > window.windowLevel }
            .sorted { $0.windowLevel < $1.windowLevel }
    }

    func close() {
        window.isHidden = true
        // They outlast this window, and the next picture may not be large.
        enlarged.forEach { $0.traitOverrides.remove(UITraitPreferredContentSizeCategory.self) }
        // The desktop holds landscape; the next screen may not.
        OrientationLock.shared.release()
    }

    /// Where the keyboard is in the window, if it's up: across the window's
    /// width at its bottom, and taller than the bottom of the safe area,
    /// which the guide follows while it's down. A frame left from before
    /// the screen turned fits none of that.
    var keyboardFrame: CGRect? {
        let frame = view.convert(keyboard.layoutFrame, to: window)
        let isUp = abs(frame.width - window.bounds.width) < 1 && abs(frame.maxY - window.bounds.maxY) < 1
            && frame.height > view.safeAreaInsets.bottom + 1
        return isUp ? frame : nil
    }

    /// The window as a PNG, with the windows over it, which show the
    /// keyboard's accessory.
    func picture() throws -> Data {
        let windowsAbove = windowsAbove
        let keyboardFrame = keyboardFrame
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            if let keyboardFrame {
                drawKeyboardStandIn(in: keyboardFrame)
            }
            for each in windowsAbove {
                let frame = each.frame.offsetBy(dx: -window.frame.minX, dy: -window.frame.minY)
                each.drawHierarchy(in: frame, afterScreenUpdates: true)
            }
        }
        return try #require(image.pngData())
    }

    /// iOS draws the keyboard in another process, so a render can't show
    /// it. This marks where it is, in the keyboard's grey.
    private func drawKeyboardStandIn(in frame: CGRect) {
        let traits = window.traitCollection
        UIColor.systemGray4.resolvedColor(with: traits).setFill()
        UIRectFill(frame)
        let label = NSAttributedString(string: "Keyboard", attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits),
            .foregroundColor: UIColor.secondaryLabel.resolvedColor(with: traits),
        ])
        let size = label.size()
        label.draw(at: CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }
}
