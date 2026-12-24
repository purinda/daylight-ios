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

    private static let middle = PointerInput.place(x: 0.5, y: 0.5)
    private static let click: [PointerInput] = [.button(.primary, pressed: true), .button(.primary, pressed: false)]

    private let sent = Sent()

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// A touch view 800 by 400 points in a window, over a picture of the
    /// same shape, and what it tells of its touches.
    private func surface(_ mode: PointerMode, takesMouse: Bool = false)
        throws -> (UIWindow, TouchSurfaceView, DesktopPointing) {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        window.isHidden = false
        // No wait is started: these tests never leave a finger resting.
        let pointing = DesktopPointing(now: { 0 }, sleep: { _ in try await suspendUntilCancelled() })
        pointing.send = { [sent] in sent.inputs.append($0) }
        let view = TouchSurfaceView(frame: window.bounds, takesMouse: takesMouse)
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
        #expect(pointing.pointer?.viewport.frame == CGRect(x: 0, y: 0, width: 800, height: 400))
        // The device turns, or the keyboard comes up.
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        view.layoutIfNeeded()
        #expect(pointing.pointer?.viewport.frame == CGRect(x: 0, y: 50, width: 400, height: 200))
        #expect(sent.inputs.isEmpty)
        #expect(view.isMultipleTouchEnabled)
    }

    @Test(arguments: [false, true])
    func aFingerThatTapsClicks(_ takesMouse: Bool) throws {
        let (window, view, _) = try surface(.touch, takesMouse: takesMouse)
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

    /// Where a mouse doesn't work the Mac, as on iPhone, its buttons do
    /// nothing. They aren't fingers.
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

    // MARK: A mouse, on iPad

    /// On iPhone the view has nothing that would tell it of a mouse.
    @Test func onlyAViewThatTakesAMouseIsToldOfOne() throws {
        let (iPhone, phoneView, _) = try surface(.touch)
        defer { iPhone.isHidden = true }
        #expect((phoneView.gestureRecognizers ?? []).isEmpty)
        #expect(phoneView.interactions.isEmpty)

        let (iPad, padView, _) = try surface(.touch, takesMouse: true)
        defer { iPad.isHidden = true }
        let hover = try #require(padView.gestureRecognizers?.compactMap { $0 as? UIHoverGestureRecognizer }.first)
        // A pencil held over the screen is not a mouse.
        let allowed = Set(hover.allowedTouchTypes.map(\.intValue))
        #expect(!allowed.contains(UITouch.TouchType.pencil.rawValue))
        #expect(allowed.contains(UITouch.TouchType.indirectPointer.rawValue))
    }

    /// What listens for a mouse mustn't take a finger, or hold one up.
    @Test func whatListensForAMouseLeavesFingersAlone() throws {
        let (window, view, _) = try surface(.touch, takesMouse: true)
        defer { window.isHidden = true }
        // iOS adds its own, for the arrow.
        let gestures = (view.gestureRecognizers ?? []).filter { $0.delegate === view }
        #expect(gestures.count == 3)
        for gesture in gestures {
            // One that watches a mouse hover never takes a touch.
            for kind in [UITouch.TouchType.direct, .pencil, .indirectPointer] where !(gesture is UIHoverGestureRecognizer) {
                let touch = StandInTouch(kind, at: point(400, 200), time: 1)
                #expect(!view.gestureRecognizer(gesture, shouldReceive: touch))
            }
            #expect(!gesture.cancelsTouchesInView)
            #expect(!gesture.delaysTouchesBegan)
        }
        #expect(view.gestureRecognizer(UITapGestureRecognizer(), shouldReceive: StandInTouch(at: .zero, time: 1)))
        // A mouse moves and scrolls at once, whatever else is recognised.
        let hover = try #require(gestures.first { $0 is UIHoverGestureRecognizer })
        let scroll = try #require(gestures.first { $0 is UIPanGestureRecognizer } as? UIPanGestureRecognizer)
        #expect(scroll.allowedScrollTypesMask == .all)
        let pinch = try #require(gestures.first { $0 is UIPinchGestureRecognizer })
        #expect(view.gestureRecognizer(hover, shouldRecognizeSimultaneouslyWith: pinch))
        #expect(view.gestureRecognizer(hover, shouldRecognizeSimultaneouslyWith: scroll))
        #expect(view.gestureRecognizer(scroll, shouldRecognizeSimultaneouslyWith: hover))
        #expect(view.gestureRecognizer(scroll, shouldRecognizeSimultaneouslyWith: UIHoverGestureRecognizer()))
        #expect(!view.gestureRecognizer(scroll, shouldRecognizeSimultaneouslyWith: UITapGestureRecognizer()))
    }

    @Test func theMacsPointerFollowsAMouseOverTheView() throws {
        let (window, view, pointing) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        view.hovered(StandInHover(.began, at: point(200, 100)))
        view.hovered(StandInHover(.changed, at: point(400, 200)))
        #expect(sent.inputs == [.place(x: 0.25, y: 0.25), Self.middle])
        // The mouse stops hovering as a button goes down, but is still here.
        view.hovered(StandInHover(.ended, at: point(400, 200)))
        #expect(pointing.pointer?.mouse.isFollowed == true)
        // It leaves the window.
        view.hovered(StandInHover(.ended, at: point(820, 100)))
        #expect(sent.inputs.last == .place(x: 1, y: 0.25))
        #expect(pointing.pointer?.mouse.isFollowed == false)
        #expect(sent.inputs.count == 3)
    }

    @Test func aMouseThatGoesOntoSomethingOverTheViewHasLeftIt() throws {
        let (window, view, pointing) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        let toolbar = UIView(frame: CGRect(x: 200, y: 0, width: 400, height: 60))
        window.addSubview(toolbar)
        view.hovered(StandInHover(.changed, at: point(400, 100)))
        view.hovered(StandInHover(.ended, at: point(400, 40)))
        #expect(pointing.pointer?.mouse.isFollowed == false)
        #expect(sent.inputs == [.place(x: 0.5, y: 0.25)])
    }

    @Test func aMousesButtonsWorkTheMacs() throws {
        let (window, view, _) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        let mouse = StandInTouch(.indirectPointer, at: point(200, 100), time: 5)
        view.touchesBegan([mouse], with: StandInEvent(.secondary))
        view.touchesMoved([mouse.moved(to: point(400, 200), time: 5.1)], with: StandInEvent([.secondary, .button(3)]))
        // The event of a touch that ends may still say its button is down.
        view.touchesEnded([mouse.moved(to: point(400, 200), time: 5.2)], with: StandInEvent(.secondary))
        #expect(sent.inputs == [.place(x: 0.25, y: 0.25), .button(.secondary, pressed: true), Self.middle,
                                .button(.middle, pressed: true), .button(.secondary, pressed: false),
                                .button(.middle, pressed: false)])
    }

    @Test(arguments: [(1, PointerButton.primary), (2, .secondary), (3, .middle), (4, .back), (5, .forward)])
    func eachOfTheMousesButtonsIsTheSameOneOnTheMac(_ number: Int, _ button: PointerButton) throws {
        let (window, view, _) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        let mouse = StandInTouch(.indirectPointer, at: point(400, 200), time: 5)
        view.touchesBegan([mouse], with: StandInEvent(.button(number)))
        view.touchesEnded([mouse], with: StandInEvent([]))
        #expect(sent.inputs == [Self.middle, .button(button, pressed: true), .button(button, pressed: false)])
    }

    /// A sixth button is none of the Mac's.
    @Test func aButtonTheMacDoesNotHaveDoesNothing() throws {
        let (window, view, _) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        let mouse = StandInTouch(.indirectPointer, at: point(400, 200), time: 5)
        view.touchesBegan([mouse], with: StandInEvent(.button(6)))
        view.touchesEnded([mouse], with: nil)
        #expect(sent.inputs == [Self.middle])
    }

    @Test func aMouseThatDoesNotSayWhichButtonIsDownClicks() throws {
        let (window, view, _) = try surface(.touch, takesMouse: true)
        defer { window.isHidden = true }
        let mouse = StandInTouch(.indirectPointer, at: point(400, 200), time: 5)
        view.touchesBegan([mouse], with: nil)
        view.touchesMoved([mouse], with: StandInEvent([]))
        view.touchesEnded([mouse], with: nil)
        #expect(sent.inputs == [Self.middle] + Self.click)
    }

    /// iOS might make a touch for each button. The first that ends leaves
    /// the other button down.
    @Test func eachButtonMayHaveATouchOfItsOwn() throws {
        let (window, view, _) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        let left = StandInTouch(.indirectPointer, at: point(400, 200), time: 5)
        let right = StandInTouch(.indirectPointer, at: point(400, 200), time: 5.1)
        view.touchesBegan([left], with: StandInEvent(.primary))
        view.touchesBegan([right], with: StandInEvent([.primary, .secondary]))
        view.touchesEnded([left], with: StandInEvent(.secondary))
        #expect(sent.inputs == [Self.middle, .button(.primary, pressed: true), .button(.secondary, pressed: true),
                                .button(.primary, pressed: false)])
        view.touchesEnded([right], with: StandInEvent([]))
        #expect(sent.inputs.last == .button(.secondary, pressed: false))
        #expect(sent.inputs.count == 5)

        // Both at once.
        view.touchesBegan([left, right], with: StandInEvent([.primary, .secondary]))
        view.touchesEnded([left, right], with: nil)
        #expect(sent.inputs.suffix(2) == [.button(.primary, pressed: false), .button(.secondary, pressed: false)])
        #expect(sent.inputs.count == 9)
    }

    @Test func aWheelScrollsWhatIsUnderTheMouse() throws {
        let (window, view, pointing) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        // A scroll the view wasn't told the beginning of.
        view.scrolled(StandInScroll(.changed, by: point(0, 5), at: point(400, 200)))
        #expect(sent.inputs.isEmpty)
        view.scrolled(StandInScroll(.began, by: point(0, 10), at: point(400, 200)))
        view.scrolled(StandInScroll(.changed, by: point(2, -20), at: point(400, 200)))
        view.scrolled(StandInScroll(.ended, by: point(0, 1), at: point(400, 200)))
        #expect(sent.inputs == [Self.middle, .scroll(right: 0, down: 10), .scroll(right: 2, down: -20),
                                .scroll(right: 0, down: 1)])
        view.scrolled(StandInScroll(.cancelled, by: point(0, 7), at: point(400, 200)))
        #expect(sent.inputs.count == 4)

        // Over something that lies on the view.
        let toolbar = UIView(frame: CGRect(x: 200, y: 0, width: 400, height: 60))
        window.addSubview(toolbar)
        view.scrolled(StandInScroll(.began, by: point(0, 10), at: point(400, 40)))
        #expect(sent.inputs.count == 4)

        // A sheet has opened, and the fingers go on.
        pointing.letGo()
        view.scrolled(StandInScroll(.changed, by: point(0, 10), at: point(400, 200)))
        #expect(sent.inputs.count == 4)
    }

    @Test func aPinchOnTheTrackpadZoomsTheViewInTouchMode() throws {
        for mode in PointerMode.allCases {
            let (window, view, pointing) = try surface(mode, takesMouse: true)
            defer { window.isHidden = true }
            view.pinched(StandInPinch(.began, by: 1.5, at: point(400, 200)))
            view.pinched(StandInPinch(.changed, by: 2, at: point(400, 200)))
            #expect(pointing.magnification.scale == (mode == .touch ? 3 : 1))
            view.pinched(StandInPinch(.ended, by: 1, at: point(400, 200)))
            view.pinched(StandInPinch(.changed, by: 0.5, at: point(400, 200)))
            #expect(pointing.magnification.scale == (mode == .touch ? 3 : 1))
        }
        #expect(sent.inputs.isEmpty)
    }

    @Test func theArrowHidesWhereItIsToldTo() throws {
        let (window, view, _) = try surface(.trackpad, takesMouse: true)
        defer { window.isHidden = true }
        let arrow = try #require(view.interactions.compactMap { $0 as? UIPointerInteraction }.first)
        #expect(arrow.delegate === view)
        let whole = UIPointerRegion(rect: view.bounds)
        func region(at place: CGPoint) -> UIPointerRegion? {
            view.pointerInteraction(arrow, regionFor: StandInArrowRequest(at: place), defaultRegion: whole)
        }
        #expect(region(at: point(400, 200)) == nil)
        view.arrowHidesIn = CGRect(x: 100, y: 0, width: 600, height: 400)
        let hidden = try #require(region(at: point(400, 200)))
        #expect(hidden.rect == CGRect(x: 100, y: 0, width: 600, height: 400))
        #expect(view.pointerInteraction(arrow, styleFor: hidden) == .hidden())
        // The black beside the picture.
        #expect(region(at: point(50, 200)) == nil)
        view.arrowHidesIn = nil
        #expect(region(at: point(400, 200)) == nil)
    }

    /// However the view loses the mouse, the Mac's button comes up once.
    @Test func aMouseThatIsTakenAwayReleasesWhatItHolds() throws {
        let losses: [(TouchSurfaceView, StandInTouch) -> Void] = [
            { view, mouse in view.touchesCancelled([mouse], with: nil) },
            { view, _ in view.removeFromSuperview() },
            { view, _ in DesktopTouchSurface.dismantleUIView(view, coordinator: ()) },
        ]
        for lose in losses {
            sent.inputs = []
            let (window, view, _) = try surface(.trackpad, takesMouse: true)
            defer { window.isHidden = true }
            let mouse = StandInTouch(.indirectPointer, at: point(400, 200), time: 5)
            view.touchesBegan([mouse], with: StandInEvent(.primary))
            lose(view, mouse)
            view.touchesMoved([mouse.moved(to: point(200, 100), time: 5.1)], with: StandInEvent(.primary))
            view.touchesEnded([mouse], with: nil)
            #expect(sent.inputs == [Self.middle] + Self.click)
        }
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
        try await until { window.touchSurface?.pointing?.pointer?.viewport.frame != nil }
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

    /// The Mac's pointer follows a mouse on iPad. On iPhone nothing listens
    /// for one.
    @Test(arguments: [DeviceKind.iPad, .iPhone], PointerMode.allCases)
    func aMouseOverTheDesktopScreenMovesTheMacsPointer(_ device: DeviceKind, _ mode: PointerMode) async throws {
        let (window, _, chrome, session) = try await desktop(on: device, pointerMode: mode)
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        let hovers = surface.gestureRecognizers?.contains { $0 is UIHoverGestureRecognizer } ?? false
        #expect(hovers == (device == .iPad))
        guard hovers else { return }

        surface.hovered(StandInHover(.changed, at: point(400, 200)))
        #expect(session.pointerInputs == [Self.middle])
        // The picture is 711 points wide, in the middle of the window.
        try await until { surface.arrowHidesIn != nil }
        #expect(surface.arrowHidesIn?.integral == CGRect(x: 44, y: 0, width: 712, height: 400))
        // The toolbar lies over the picture, and takes the mouse there.
        try await until { window.hitTest(self.point(400, 40), with: nil) !== surface }
        surface.hovered(StandInHover(.ended, at: point(400, 40)))
        #expect(surface.pointing?.pointer?.mouse.isFollowed == false)
        #expect(session.pointerInputs == [Self.middle])
        try await until { surface.arrowHidesIn == nil }
        // Everywhere else the mouse is over the desktop.
        #expect(window.hitTest(point(400, 200), with: nil) === surface)
        #expect(window.hitTest(point(10, 390), with: nil) === surface)
        chrome.close()
        try await until { window.hitTest(self.point(400, 60), with: nil) === surface }
    }

    @Test func theToolbarsPointerModeChangesWhatATouchDoes() async throws {
        let (window, harness, _, session) = try await desktop()
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        harness.model.switchDesktopPointerMode(to: .touch)
        try await until { surface.pointing?.pointer?.mode == .touch }
        // The middle of the window is the middle of the picture.
        let finger = StandInTouch(at: point(400, 200), time: 3)
        surface.touchesBegan([finger], with: nil)
        surface.touchesEnded([finger.moved(to: point(400, 200), time: 3.1)], with: nil)
        // A quarter of the way down the picture, and its left edge.
        let frame = try #require(surface.pointing?.pointer?.viewport.frame)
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

    /// The spaces a desktop shows in: iPhone in landscape, iPad both ways,
    /// and iPad windows that are narrow and short. Half their real size,
    /// so that each fits on the screen of the iPhone these run on.
    nonisolated static let spaces = [CGSize(width: 400, height: 184), CGSize(width: 400, height: 276),
                                     CGSize(width: 276, height: 400), CGSize(width: 160, height: 417),
                                     CGSize(width: 400, height: 150)]

    /// Checks that the window shows the quartered picture just where the
    /// touches have it: at each point of a grid, the colour of the quarter
    /// that a tap there would click, and black where it would click
    /// nothing.
    private func expectDrawn(_ window: UIWindow, as viewport: DesktopViewport,
                             sourceLocation: SourceLocation = #_sourceLocation) {
        let shot = Screenshot(of: window)
        // What brings the toolbar back lies over the picture there.
        let grabber = CGRect(x: window.bounds.midX - 44, y: 0, width: 88, height: 50)
        var seen: Set<Shade> = []
        for column in 1..<12 {
            for row in 1..<12 {
                let at = CGPoint(x: window.bounds.width * CGFloat(column) / 12,
                                 y: window.bounds.height * CGFloat(row) / 12)
                guard !grabber.contains(at) else { continue }
                // Colours run into each other for a point or two where they
                // meet, so points near an edge tell nothing.
                let around = [(-3, -3), (3, -3), (-3, 3), (3, 3)].map { dx, dy in
                    Self.shade(of: viewport.place(at: CGPoint(x: at.x + CGFloat(dx), y: at.y + CGFloat(dy))))
                }
                guard Set(around).count == 1 else { continue }
                seen.insert(around[0])
                #expect(shot.shade(at: at).isNear(around[0]), "at \(at): \(shot.shade(at: at)), not \(around[0])",
                        sourceLocation: sourceLocation)
            }
        }
        #expect(seen.count >= 2, "the grid saw too little of the picture", sourceLocation: sourceLocation)
    }

    /// Whether the view that draws the pictures is `width` points wide on
    /// the screen. SwiftUI lays a view out in whole pixels, so it may be
    /// one of them out, enlarged as the picture is.
    private func isDrawn(in window: UIWindow, _ width: CGFloat) -> Bool {
        guard let host = window.pictureHost else { return false }
        return abs(host.convert(host.bounds, to: window).width - width) < 1
    }

    /// The quartered picture's colour at `place`, or black where there is
    /// no picture.
    private static func shade(of place: PicturePlace?) -> Shade {
        guard let place else { return .black }
        return Shade.quarters[(place.y < 0.5 ? 0 : 2) + (place.x < 0.5 ? 0 : 1)]
    }

    /// What a pinch shows and what a tap then clicks must agree, on every
    /// shape of screen.
    @Test(arguments: spaces)
    func aPinchInTouchModeEnlargesWhatIsUnderTheFingers(_ size: CGSize) async throws {
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180))
        let (window, harness, chrome, session) = try await desktop(pointerMode: .touch, pictures: pictures, size: size)
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        let pointing = try #require(surface.pointing)
        // The toolbar and the hint would cover the picture.
        chrome.close()
        let centre = point(size.width / 2, size.height / 2)
        try await until {
            Screenshot(of: window).shade(at: self.point(centre.x - 20, centre.y - 20)).isNear(.red)
        }
        expectDrawn(window, as: try #require(pointing.pointer).viewport)

        // Two fingers part up and to the left of the middle.
        let left = StandInTouch(at: point(centre.x - 60, centre.y - 10), time: 1)
        let right = StandInTouch(at: point(centre.x, centre.y - 10), time: 1)
        surface.touchesBegan([left, right], with: nil)
        surface.touchesMoved([left.moved(to: point(centre.x - 70, centre.y - 10), time: 1.1),
                              right.moved(to: point(centre.x + 10, centre.y - 10), time: 1.1)], with: nil)
        surface.touchesMoved([left.moved(to: point(centre.x - 100, centre.y - 10), time: 1.2),
                              right.moved(to: point(centre.x + 40, centre.y - 10), time: 1.2)], with: nil)
        surface.touchesEnded([left, right], with: nil)
        let pinched = try #require(pointing.pointer).viewport
        #expect(abs(pinched.zoom - 1.75) < 1e-6)
        #expect(session.pointerInputs.isEmpty)
        try await until { self.isDrawn(in: window, size.width * 1.75) }
        expectDrawn(window, as: pinched)
        // The touches are still taken over the whole screen, and only there.
        #expect(surface.convert(surface.bounds, to: window) == window.bounds)

        // The device turns, or the window is made another size.
        window.frame = CGRect(x: 0, y: 0, width: size.height, height: size.width)
        try await until { pointing.pointer?.viewport.space == window.bounds.size }
        try await until { self.isDrawn(in: window, size.height * 1.75) }
        expectDrawn(window, as: try #require(pointing.pointer).viewport)

        // This Mac doesn't say where its pointer is, so Trackpad mode can't
        // pinch back, and shows the whole desktop.
        harness.model.switchDesktopPointerMode(to: .trackpad)
        try await until { pointing.pointer?.mode == .trackpad }
        try await until { self.isDrawn(in: window, size.height) }
        let whole = try #require(pointing.pointer).viewport
        #expect(whole.showsAll)
        expectDrawn(window, as: whole)
        #expect(session.pointerInputs.isEmpty)
    }

    /// The picture that shows is the one the pointer is then in, on every
    /// shape of screen, and the Mac is asked only while its desktop is open.
    @Test(arguments: spaces)
    func aPinchedPictureFollowsThePointerInTrackpadMode(_ size: CGSize) async throws {
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180))
        let (window, _, chrome, session) = try await desktop(pictures: pictures, size: size)
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        let pointing = try #require(surface.pointing)
        chrome.close()
        #expect(pictures.follows == 1)
        pictures.report(.shown(PicturePlace(x: 0.3, y: 0.4)))
        try await until { pointing.pointer?.reported != nil }

        // Two fingers part anywhere.
        let left = StandInTouch(at: point(20, 100), time: 1), right = StandInTouch(at: point(80, 100), time: 1)
        surface.touchesBegan([left, right], with: nil)
        surface.touchesMoved([left.moved(to: point(10, 100), time: 1.1),
                              right.moved(to: point(90, 100), time: 1.1)], with: nil)
        surface.touchesMoved([left.moved(to: point(0, 100), time: 1.2),
                              right.moved(to: point(140, 100), time: 1.2)], with: nil)
        surface.touchesEnded([left, right], with: nil)
        try await until { self.isDrawn(in: window, size.width * 1.75) }
        #expect(abs(try #require(pointing.pointer).viewport.zoom - 1.75) < 1e-6)
        expectDrawn(window, as: try #require(pointing.pointer).viewport)

        // The pointer goes to a corner of the Mac's display, and the picture
        // with it.
        for corner in [PicturePlace(x: 1, y: 1), PicturePlace(x: 0, y: 0)] {
            let before = pointing.magnification
            pictures.report(.shown(corner))
            try await until { pointing.pointer?.reported == .shown(corner) }
            #expect(pointing.magnification != before)
            let shown = try #require(pointing.pointer).viewport
            #expect(shown.shows(at: try #require(shown.point(of: corner))))
            try await until {
                let host = window.pictureHost
                let drawn = host.map { $0.convert($0.bounds, to: window).midX } ?? .nan
                let meant = size.width / 2 + pointing.magnification.offset.width
                return abs(drawn - meant) < 1
            }
            expectDrawn(window, as: shown)
        }
        #expect(session.pointerInputs.isEmpty)

        session.end(.endedByHost)
        try await until { pictures.unfollows == 1 }
        #expect(pictures.follows == 1)
    }

    /// An iPad window may be narrower than the toolbar. The picture still
    /// fits the window, and doesn't change size as the toolbar comes and
    /// goes.
    @Test(arguments: [CGSize(width: 320, height: 417), CGSize(width: 375, height: 400)])
    func thePictureFitsAWindowNarrowerThanTheToolbar(_ size: CGSize) async throws {
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180))
        let (window, _, chrome, _) = try await desktop(pictures: pictures, size: size)
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        window.layoutIfNeeded()
        #expect(chrome.showsToolbar)
        #expect(surface.convert(surface.bounds, to: window) == window.bounds)
        #expect(isDrawn(in: window, size.width))

        chrome.close()
        try await until { window.pictureHost?.window != nil && !chrome.showsToolbar }
        window.layoutIfNeeded()
        #expect(surface.convert(surface.bounds, to: window) == window.bounds)
        #expect(isDrawn(in: window, size.width))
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

    enum Interruption: CaseIterable {
        case sheet, alert, inactive, background, pointerMode
    }

    /// Two of the mouse's buttons are down when something interrupts, and
    /// the hand goes on dragging. Both come up on the Mac at once, and the
    /// rest of the drag does nothing. The mouse works again after that.
    @Test(arguments: Interruption.allCases, PointerMode.allCases)
    func whateverInterruptsAMousesDragReleasesItsButtons(_ interruption: Interruption, _ mode: PointerMode)
        async throws {
        let phase = StandInPhase()
        let (window, harness, chrome, session) = try await desktop(on: .iPad, pointerMode: mode, phase: phase)
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        let mouse = StandInTouch(.indirectPointer, at: point(400, 200), time: 1)
        let both = StandInEvent([.primary, .secondary])
        surface.touchesBegan([mouse], with: both)
        try await until { surface.arrowHidesIn != nil }
        #expect(session.pointerInputs == [Self.middle, .button(.primary, pressed: true),
                                          .button(.secondary, pressed: true)])

        switch interruption {
        case .sheet: chrome.open(.controls)
        case .alert:
            harness.account.signInResult = .failure(.failed)
            await harness.model.signIn()
        case .inactive: phase.phase = .inactive
        case .background: phase.phase = .background
        case .pointerMode: harness.model.switchDesktopPointerMode(to: mode == .touch ? .trackpad : .touch)
        }
        try await until { session.pointerInputs.count == 5 }
        #expect(session.pointerInputs.suffix(2) == [.button(.primary, pressed: false),
                                                    .button(.secondary, pressed: false)])
        try await until { surface.arrowHidesIn == nil }
        surface.touchesMoved([mouse.moved(to: point(200, 100), time: 1.1)], with: both)
        surface.touchesMoved([mouse.moved(to: point(200, 100), time: 1.2)], with: StandInEvent(.secondary))
        surface.touchesEnded([mouse.moved(to: point(200, 100), time: 1.3)], with: nil)
        #expect(session.pointerInputs.count == 5)
        #expect(surface.arrowHidesIn == nil)

        switch interruption {
        case .sheet: chrome.sheet = nil
        case .alert: harness.model.dismissAccountAlert(try #require(harness.model.accountAlert))
        case .inactive, .background: phase.phase = .active
        case .pointerMode: break
        }
        try await until { window.rootViewController?.presentedViewController == nil }
        let click = StandInTouch(.indirectPointer, at: point(400, 200), time: 5)
        surface.touchesBegan([click], with: StandInEvent(.primary))
        surface.touchesEnded([click], with: nil)
        #expect(session.pointerInputs.dropFirst(5).filter { $0 != Self.middle } == Self.click)
    }

    /// The Mac lets go of everything when a session ends, however it does.
    /// Here, nothing of the drag is kept for the next desktop.
    @Test func aDesktopThatEndsDuringAMousesDragForgetsIt() async throws {
        let (window, _, _, session) = try await desktop(on: .iPad)
        defer { window.isHidden = true }
        let surface = try await touchSurface(in: window)
        let pointing = try #require(surface.pointing)
        let mouse = StandInTouch(.indirectPointer, at: point(400, 200), time: 1)
        surface.touchesBegan([mouse], with: StandInEvent(.primary))
        session.end(.endedByHost)
        try await until { window.touchSurface == nil }
        #expect(pointing.pointer == nil && pointing.arrowHidesIn == nil)
        #expect(surface.pointing == nil)
        surface.touchesMoved([mouse.moved(to: point(200, 100), time: 1.1)], with: StandInEvent(.primary))
        surface.touchesEnded([mouse], with: nil)
        #expect(pointing.pointer == nil)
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
