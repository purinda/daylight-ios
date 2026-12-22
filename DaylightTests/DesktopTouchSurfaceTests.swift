import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// The view that takes the touches on the desktop, and the desktop screen
/// with it: made-up touches go in, and what reaches the Mac comes out.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct DesktopTouchSurfaceTests {
    /// What was sent to the Mac, in order.
    private final class Sent {
        var inputs: [PointerInput] = []
    }

    /// Remembers what the desktop screen asked of the device's
    /// orientation, and turns nothing. The real lock turns the simulator,
    /// and with it the windows other suites have open.
    private final class StandInOrientation: OrientationHolding {
        enum Ask { case holdLandscape, release }
        private(set) var asks: [Ask] = []

        func holdLandscape() { asks.append(.holdLandscape) }
        func release() { asks.append(.release) }
    }

    private static let middle = PointerInput.place(x: 0.5, y: 0.5)
    private static let click: [PointerInput] = [.button(.primary, pressed: true), .button(.primary, pressed: false)]

    private let sent = Sent()

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// A touch view 800 by 400 points in a window, over a picture of the
    /// same shape, and what it tells of its touches.
    private func surface(_ mode: PointerMode) throws -> (UIWindow, TouchSurfaceView, DesktopPointing) {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        window.isHidden = false
        // No wait is started: these tests never leave a finger resting.
        let pointing = DesktopPointing(now: { 0 }, sleep: { _ in try await suspendUntilCancelled() })
        pointing.send = { [sent] in sent.inputs.append($0) }
        let view = TouchSurfaceView(frame: window.bounds)
        view.pointing = pointing
        view.picture = CGSize(width: 1600, height: 800)
        view.mode = mode
        window.addSubview(view)
        view.layoutIfNeeded()
        return (window, view, pointing)
    }

    @Test func tellsHowLargeItsSpaceIsAndSendsNothingForThat() throws {
        let (window, view, pointing) = try surface(.trackpad)
        defer { window.isHidden = true }
        #expect(pointing.frame == CGRect(x: 0, y: 0, width: 800, height: 400))
        // The device turns, or the keyboard comes up.
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        view.layoutIfNeeded()
        #expect(pointing.frame == CGRect(x: 0, y: 50, width: 400, height: 200))
        #expect(sent.inputs.isEmpty)
        #expect(view.isMultipleTouchEnabled)
    }

    @Test func aFingerThatTapsClicks() throws {
        let (window, view, _) = try surface(.touch)
        defer { window.isHidden = true }
        let finger = StandInTouch(at: point(200, 300), time: 5)
        view.touchesBegan([finger], with: nil)
        view.touchesEnded([finger.moved(to: point(202, 301), time: 5.1)], with: nil)
        #expect(sent.inputs == [.place(x: 0.25, y: 0.75)] + Self.click)
    }

    @Test func aPencilCountsAsAFinger() throws {
        let (window, view, _) = try surface(.trackpad)
        defer { window.isHidden = true }
        let pencil = StandInTouch(.pencil, at: point(200, 300), time: 5)
        view.touchesBegan([pencil], with: nil)
        view.touchesEnded([pencil.moved(to: point(200, 300), time: 5.1)], with: nil)
        #expect(sent.inputs == [Self.middle] + Self.click)
    }

    /// Two fingers one above the other, moving down together.
    @Test func fingersThatMoveAtTheSameMomentAreToldOfTogether() throws {
        let (window, view, _) = try surface(.trackpad)
        defer { window.isHidden = true }
        let upper = StandInTouch(at: point(400, 100), time: 1)
        let lower = StandInTouch(at: point(400, 180), time: 1)
        view.touchesBegan([upper, lower], with: nil)
        view.touchesMoved([upper.moved(to: point(400, 130), time: 1.1), lower.moved(to: point(400, 210), time: 1.1)],
                          with: nil)
        view.touchesMoved([upper.moved(to: point(400, 150), time: 1.2), lower.moved(to: point(400, 230), time: 1.2)],
                          with: nil)
        view.touchesEnded([upper, lower], with: nil)
        #expect(sent.inputs == [Self.middle, .scroll(right: 0, down: 20)])
    }

    /// A mouse or trackpad joined to the device has a pointer of its own,
    /// which is not a touch.
    @Test func thePointerOfAMouseIsNotAFinger() throws {
        let (window, view, _) = try surface(.touch)
        defer { window.isHidden = true }
        let mouse = StandInTouch(.indirectPointer, at: point(200, 300), time: 5)
        view.touchesBegan([mouse], with: nil)
        view.touchesMoved([mouse.moved(to: point(300, 300), time: 5.05)], with: nil)
        view.touchesEnded([mouse.moved(to: point(300, 300), time: 5.1)], with: nil)
        view.touchesCancelled([mouse], with: nil)
        #expect(sent.inputs.isEmpty)
    }

    /// A drag under way in Trackpad mode: double-tap, and move.
    private func drag(on view: TouchSurfaceView) -> StandInTouch {
        let tap = StandInTouch(at: point(100, 100), time: 1)
        view.touchesBegan([tap], with: nil)
        view.touchesEnded([tap.moved(to: point(100, 100), time: 1.05)], with: nil)
        let finger = StandInTouch(at: point(100, 100), time: 1.1)
        view.touchesBegan([finger], with: nil)
        view.touchesMoved([finger.moved(to: point(120, 100), time: 1.12)], with: nil)
        #expect(sent.inputs == [Self.middle] + Self.click + [.button(.primary, pressed: true)])
        sent.inputs = []
        return finger
    }

    @Test func touchesTheSystemTakesAwayReleaseWhatIsHeld() throws {
        let (window, view, _) = try surface(.trackpad)
        defer { window.isHidden = true }
        let finger = drag(on: view)
        view.touchesCancelled([finger], with: nil)
        #expect(sent.inputs == [.button(.primary, pressed: false)])
    }

    @Test func aViewThatLeavesItsWindowReleasesWhatIsHeld() throws {
        let (window, view, _) = try surface(.trackpad)
        defer { window.isHidden = true }
        _ = drag(on: view)
        view.removeFromSuperview()
        #expect(sent.inputs == [.button(.primary, pressed: false)])
    }

    // MARK: The desktop screen

    /// Studio Mac's desktop open on the screen, in a window 800 by 400
    /// points, and the session it sends to. The sample picture is 16:9, so
    /// it is 711 points wide in the middle of the window.
    private func desktop(pointerMode: PointerMode = .trackpad, orientation: StandInOrientation = StandInOrientation())
        async throws -> (UIWindow, Harness, DesktopChrome, FakeDesktopSession) {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio],
                              pointerMode: pointerMode)
        harness.model.becameActive()
        harness.model.connect(to: SampleMacs.studio.id)
        await harness.model.connectTask?.value
        let session = try #require(harness.connections.session)
        let chrome = DesktopChrome(sleep: { _ in try await suspendUntilCancelled() })
        let (window, _) = try window(showing: DesktopView(model: harness.model, chrome: chrome,
                                                          orientation: orientation),
                                     size: CGSize(width: 800, height: 400))
        return (window, harness, chrome, session)
    }

    /// On iPhone the desktop holds landscape while it is on screen (A3).
    @Test func theDesktopScreenHoldsLandscapeWhileItIsOpenAndReleasesItWhenItGoes() async throws {
        let orientation = StandInOrientation()
        let (window, harness, _, session) = try await desktop(orientation: orientation)
        defer { window.isHidden = true }
        try await until { orientation.asks == [.holdLandscape] }
        _ = try await touchSurface(in: window)

        // The Mac ends the session: the screen stays, behind the alert that
        // says why, and still holds landscape.
        session.end(.endedByHost)
        #expect(harness.model.connection == .ended(.studio))
        try await until { window.touchSurface == nil }
        #expect(orientation.asks == [.holdLandscape])

        // The screen goes.
        let screen = try #require(window.rootViewController as? UIHostingController<AnyView>)
        screen.rootView = AnyView(Color.black)
        try await until { orientation.asks == [.holdLandscape, .release] }
    }

    /// The view that takes the desktop's touches, once the screen has it
    /// and it knows its size.
    private func touchSurface(in window: UIWindow) async throws -> TouchSurfaceView {
        try await until { window.touchSurface?.pointing?.frame != nil }
        return try #require(window.touchSurface)
    }

    @Test func openingADesktopSendsTheMacNothing() async throws {
        let (window, harness, _, session) = try await desktop()
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        #expect(session.pointerInputs.isEmpty)
        // It lies over the whole screen, as the picture does.
        #expect(surface.convert(surface.bounds, to: window) == window.bounds)
        #expect(surface.picture == harness.model.desktop?.pictureSize)
        #expect(surface.mode == .trackpad)
    }

    @Test func aTapOnTheDesktopScreenClicksOnTheMac() async throws {
        let (window, _, _, session) = try await desktop()
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        let finger = StandInTouch(at: point(300, 250), time: 3)
        surface.touchesBegan([finger], with: nil)
        surface.touchesEnded([finger.moved(to: point(300, 250), time: 3.1)], with: nil)
        #expect(session.pointerInputs == [Self.middle] + Self.click)
    }

    @Test func theToolbarsPointerModeChangesWhatATouchDoes() async throws {
        let (window, harness, _, session) = try await desktop()
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        harness.model.switchDesktopPointerMode(to: .touch)
        try await until { surface.mode == .touch }
        // The middle of the window is the middle of the picture.
        let finger = StandInTouch(at: point(400, 200), time: 3)
        surface.touchesBegan([finger], with: nil)
        surface.touchesEnded([finger.moved(to: point(400, 200), time: 3.1)], with: nil)
        // A quarter of the way down the picture, and its left edge.
        let frame = try #require(surface.pointing?.frame)
        let corner = StandInTouch(at: point(frame.minX, 100), time: 4)
        surface.touchesBegan([corner], with: nil)
        surface.touchesEnded([corner.moved(to: point(frame.minX, 100), time: 4.1)], with: nil)
        #expect(session.pointerInputs == [Self.middle] + Self.click + [.place(x: 0, y: 0.25)] + Self.click)
        // The black beside the picture takes no click.
        let beside = StandInTouch(at: point(frame.minX - 20, 100), time: 5)
        surface.touchesBegan([beside], with: nil)
        surface.touchesEnded([beside.moved(to: point(frame.minX - 20, 100), time: 5.1)], with: nil)
        #expect(session.pointerInputs.count == 6)
    }

    @Test func aSheetOverTheDesktopReleasesWhatIsHeld() async throws {
        let (window, _, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        _ = dragOnTheMac(surface, session)
        chrome.open(.controls)
        try await until { session.pointerInputs.last == .button(.primary, pressed: false) }
        #expect(session.pointerInputs.count == 5)
    }

    @Test func aDesktopThatEndsTakesNoMoreTouches() async throws {
        let (window, harness, _, session) = try await desktop()
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        _ = dragOnTheMac(surface, session)
        harness.model.disconnect()
        try await until { window.touchSurface == nil }
        #expect(surface.pointing == nil)
    }

    /// A drag under way on the desktop screen, in Trackpad mode.
    private func dragOnTheMac(_ surface: TouchSurfaceView, _ session: FakeDesktopSession) -> StandInTouch {
        let tap = StandInTouch(at: point(100, 100), time: 1)
        surface.touchesBegan([tap], with: nil)
        surface.touchesEnded([tap.moved(to: point(100, 100), time: 1.05)], with: nil)
        let finger = StandInTouch(at: point(100, 100), time: 1.1)
        surface.touchesBegan([finger], with: nil)
        surface.touchesMoved([finger.moved(to: point(120, 100), time: 1.12)], with: nil)
        #expect(session.pointerInputs == [Self.middle] + Self.click + [.button(.primary, pressed: true)])
        return finger
    }
}

extension UIView {
    /// The view that takes a desktop's touches, if this view or one in it
    /// is one.
    var touchSurface: TouchSurfaceView? {
        if let surface = self as? TouchSurfaceView { return surface }
        return subviews.lazy.compactMap(\.touchSurface).first
    }
}
