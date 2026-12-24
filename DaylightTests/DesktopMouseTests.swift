import CoreGraphics
import Foundation
import Testing
@testable import Daylight

/// What a mouse or trackpad joined to an iPad does to the Mac, from made-up
/// movements. It does the same in both pointer modes unless said otherwise.
struct DesktopMouseTests {
    /// The picture is 800 by 400, with 100 points of black above and below.
    private static let space = CGSize(width: 800, height: 600)
    private static let picture = CGSize(width: 1600, height: 800)
    private static let middle = PointerInput.place(x: 0.5, y: 0.5)
    private static let click: [PointerInput] = [.button(.primary, pressed: true), .button(.primary, pressed: false)]

    private static func pointer(_ mode: PointerMode) -> DesktopPointer {
        DesktopPointer(mode: mode, viewport: DesktopViewport(picture: picture, in: space))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: Moving

    @Test(arguments: PointerMode.allCases)
    func theMacsPointerGoesWhereTheMouseIs(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.mouseMoved(to: point(200, 200)), sends: [.place(x: 0.25, y: 0.25)])
        #expect(pointer.mouse.isFollowed)
        expect(pointer.mouseMoved(to: point(600, 400)), sends: [.place(x: 0.75, y: 0.75)])
        // The Mac isn't told again of a mouse that hasn't moved.
        expect(pointer.mouseMoved(to: point(600, 400)), sends: [])
        // The picture's edges are in the picture.
        expect(pointer.mouseMoved(to: point(0, 100)), sends: [.place(x: 0, y: 0)])
        expect(pointer.mouseMoved(to: point(800, 500)), sends: [.place(x: 1, y: 1)])
        #expect(pointer.mouse.isFollowed)
        #expect(pointer.held == nil)
        #expect(pointer.deadline == nil)
    }

    @Test(arguments: PointerMode.allCases)
    func theMacsPointerStopsAtTheEdgeTheMouseLeavesThePictureBy(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        // Black, before the mouse has been over the picture.
        expect(pointer.mouseMoved(to: point(400, 40)), sends: [])
        _ = pointer.mouseMoved(to: point(400, 480))
        // It moves fast, and is next seen well past the edge.
        expect(pointer.mouseMoved(to: point(600, 580)), sends: [.place(x: 0.75, y: 1)])
        #expect(!pointer.mouse.isFollowed)
        // Along the black, the Mac's pointer stays where it stopped.
        expect(pointer.mouseMoved(to: point(200, 560)), sends: [])
        expect(pointer.mouseMoved(to: point(100, 20)), sends: [])
        // It comes back wherever the mouse does.
        expect(pointer.mouseMoved(to: point(200, 200)), sends: [.place(x: 0.25, y: 0.25)])
        #expect(pointer.mouse.isFollowed)
    }

    @Test(arguments: PointerMode.allCases)
    func aMouseThatLeavesTheDesktopStopsAtTheEdgeOnlyIfItWentPastIt(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        expect(pointer.mouseLeft(at: point(900, 300)), sends: [])
        // Past the side of the window, where the picture has no black.
        _ = pointer.mouseMoved(to: point(780, 300))
        expect(pointer.mouseLeft(at: point(820, 300)), sends: [.place(x: 1, y: 0.5)])
        #expect(!pointer.mouse.isFollowed)
        // Onto the toolbar, which lies over the picture.
        _ = pointer.mouseMoved(to: point(400, 160))
        expect(pointer.mouseLeft(at: point(400, 120)), sends: [])
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.mouseLeft(at: point(400, 20)), sends: [])
    }

    /// Pinched to twice its size about its middle, the picture goes on past
    /// every side of the space except the top and bottom, where it now
    /// covers the black.
    @Test func overAPinchedPictureTheMousePointsAtWhatShowsUnderIt() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(350, 300), time: 0)
        _ = pointer.touchBegan(2, at: point(450, 300), time: 0)
        _ = pointer.touchesMoved([1: point(340, 300), 2: point(460, 300)], time: 0.1)
        _ = pointer.touchesMoved([1: point(280, 300), 2: point(520, 300)], time: 0.2)
        _ = pointer.touchEnded(1, time: 0.3)
        _ = pointer.touchEnded(2, time: 0.3)
        expect(pointer.viewport.frame, is: CGRect(x: -400, y: -100, width: 1600, height: 800))
        expect(pointer.mouseMoved(to: point(200, 100)), sends: [.place(x: 0.375, y: 0.25)])
        // Leaving the window, it stops at the last of the picture that
        // shows, not at the picture's own edge, out of sight.
        expect(pointer.mouseLeft(at: point(-300, 100)), sends: [.place(x: 0.25, y: 0.25)])
    }

    @Test func noPictureTakesNoMouse() {
        for space in [CGSize.zero, CGSize(width: 800, height: 0)] {
            var pointer = DesktopPointer(mode: .touch, viewport: DesktopViewport(picture: Self.picture, in: space))
            expect(pointer.mouseMoved(to: point(0, 0)), sends: [])
            expect(pointer.mouseLeft(at: point(10, 10)), sends: [])
            #expect(!pointer.mouse.isFollowed)
        }
        var pointer = Self.pointer(.touch)
        expect(pointer.mouseMoved(to: point(.nan, 300)), sends: [])
        #expect(!pointer.mouse.isFollowed)
    }

    // MARK: With fingers

    @Test func aFingerInTrackpadModeGoesOnFromWhereTheMouseLeftThePointer() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.mouseMoved(to: point(200, 200))
        _ = pointer.touchBegan(1, at: point(700, 550), time: 1)
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.touchEnded(1, time: 1.1), sends: Self.click)
        _ = pointer.touchBegan(2, at: point(700, 550), time: 3)
        _ = pointer.touchMoved(2, to: point(720, 550), time: 4)
        expect(pointer.touchMoved(2, to: point(750, 550), time: 5), sends: [.move(right: 30, down: 0)])
        _ = pointer.touchEnded(2, time: 6)
        #expect(pointer.placement == .trackpad)
        // The finger has moved the pointer, so the mouse takes it back even
        // if it hasn't moved itself.
        expect(pointer.mouseMoved(to: point(200, 200)), sends: [.place(x: 0.25, y: 0.25)])
    }

    /// After Touch mode a finger starts from the middle, unless a mouse has
    /// put the pointer somewhere since.
    @Test func afterTouchModeAFingerStillStartsFromTheMiddle() {
        for mouseMoves in [false, true] {
            var pointer = Self.pointer(.touch)
            _ = pointer.mouseMoved(to: point(600, 400))
            _ = pointer.touchBegan(1, at: point(200, 200), time: 0)
            expect(pointer.touchEnded(1, time: 0.1), sends: [.place(x: 0.25, y: 0.25)] + Self.click)
            _ = pointer.switchMode(to: .trackpad)
            if mouseMoves { _ = pointer.mouseMoved(to: point(600, 400)) }
            _ = pointer.touchBegan(2, at: point(100, 100), time: 2)
            expect(pointer.touchEnded(2, time: 2.1), sends: (mouseMoves ? [] : [Self.middle]) + Self.click)
        }
    }

    @Test(arguments: PointerMode.allCases)
    func aMouseThatMovesWhileAFingerIsDownDoesNothing(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        _ = pointer.mouseMoved(to: point(400, 300))
        _ = pointer.touchBegan(1, at: point(200, 200), time: 0)
        expect(pointer.mouseMoved(to: point(600, 400)), sends: [])
        expect(pointer.mouseLeft(at: point(900, 400)), sends: [])
        #expect(!pointer.mouse.isFollowed)
        // The finger does what it would without a mouse.
        expect(pointer.touchEnded(1, time: 0.1),
               sends: (mode == .touch ? [.place(x: 0.25, y: 0.25)] : []) + Self.click)
        expect(pointer.mouseMoved(to: point(600, 400)), sends: [.place(x: 0.75, y: 0.75)])
    }

    @Test(arguments: PointerMode.allCases)
    func nothingFollowsTheMouseUntilItMovesOnceToldToLetGo(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        _ = pointer.mouseMoved(to: point(400, 300))
        expect(pointer.letGo(), sends: [])
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.mouseMoved(to: point(200, 200)), sends: [.place(x: 0.25, y: 0.25)])
        #expect(pointer.mouse.isFollowed)
    }

    // MARK: The iPad's own arrow

    /// There is always one pointer to see over the picture: the Mac's while
    /// it is where the mouse is, and the iPad's arrow otherwise.
    @Test(arguments: PointerMode.allCases)
    func theArrowHidesOverThePictureWhileTheMacsPointerFollowsTheMouse(_ mode: PointerMode) {
        let whole = CGRect(x: 0, y: 100, width: 800, height: 400)
        var pointer = Self.pointer(mode)
        #expect(pointer.arrowHidesIn == nil)
        _ = pointer.mouseMoved(to: point(400, 300))
        #expect(pointer.arrowHidesIn == whole)
        // Over the black, which isn't in the picture even during a drag.
        _ = pointer.mouseMoved(to: point(400, 40))
        #expect(pointer.arrowHidesIn == nil)
        _ = pointer.mousePressed([.primary], at: point(400, 300))
        _ = pointer.mouseDragged(to: point(400, 40))
        #expect(pointer.arrowHidesIn == whole)
        _ = pointer.mouseReleased(at: point(400, 40))
        #expect(pointer.arrowHidesIn == nil)
        // A press that began on the black takes the Mac's pointer nowhere.
        _ = pointer.mousePressed([.primary], at: point(400, 40))
        _ = pointer.mouseDragged(to: point(400, 300))
        #expect(pointer.arrowHidesIn == nil)
        _ = pointer.mouseReleased(at: point(400, 300))
        // A finger moves the Mac's pointer away from the mouse.
        _ = pointer.mouseMoved(to: point(400, 300))
        _ = pointer.touchBegan(1, at: point(200, 200), time: 0)
        #expect(pointer.arrowHidesIn == nil)
        _ = pointer.touchEnded(1, time: 0.1)
        #expect(pointer.arrowHidesIn == nil)
        // A sheet opens during a drag, which goes on.
        _ = pointer.mousePressed([.primary], at: point(400, 300))
        #expect(pointer.arrowHidesIn == whole)
        _ = pointer.letGo()
        _ = pointer.mouseDragged(to: point(410, 300))
        #expect(pointer.arrowHidesIn == nil)
    }

    @Test func theArrowHidesOnlyWhereAPinchedPictureShows() {
        var pointer = Self.pointer(.touch)
        _ = pointer.mouseMoved(to: point(400, 300))
        pointer.mousePinchBegan(at: point(400, 300))
        pointer.mousePinched(by: 2, at: point(400, 300))
        expect(pointer.arrowHidesIn, is: CGRect(origin: .zero, size: Self.space))
    }

    // MARK: Buttons

    private func down(_ button: PointerButton) -> PointerInput { .button(button, pressed: true) }
    private func up(_ button: PointerButton) -> PointerInput { .button(button, pressed: false) }

    @Test(arguments: PointerMode.allCases, PointerButton.allCases)
    func aButtonGoesDownAndUpAsItDoesOnTheMouse(_ mode: PointerMode, _ button: PointerButton) {
        var pointer = Self.pointer(mode)
        _ = pointer.mouseMoved(to: point(200, 200))
        expect(pointer.mousePressed([button], at: point(200, 200)), sends: [down(button)])
        #expect(pointer.mouse.held == [button])
        // It isn't a hold, and needs no time.
        #expect(pointer.deadline == nil)
        expect(pointer.mouseReleased(at: point(200, 200)), sends: [up(button)])
        #expect(pointer.mouse.held.isEmpty)
        // A second click in the same place is a double-click on the Mac.
        expect(pointer.mousePressed([button], at: point(200, 200)), sends: [down(button)])
        expect(pointer.mouseReleased(at: point(200, 200)), sends: [up(button)])
        #expect(pointer.mouse.isFollowed)
    }

    /// The Mac takes no button before it has been told a place, and clicks
    /// where its pointer is.
    @Test func aClickGoesWhereTheMouseIsThoughItWasNotSeenToMoveThere() {
        var pointer = Self.pointer(.trackpad)
        expect(pointer.mousePressed([.primary], at: point(200, 200)), sends: [.place(x: 0.25, y: 0.25), down(.primary)])
        expect(pointer.mouseReleased(at: point(208, 200)), sends: [.place(x: 0.26, y: 0.25), up(.primary)])
    }

    @Test(arguments: PointerMode.allCases)
    func aDragGoesAlongThePicturesEdgeUntilTheButtonComesUp(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        _ = pointer.mousePressed([.primary], at: point(400, 300))
        expect(pointer.mouseDragged(to: point(600, 400)), sends: [.place(x: 0.75, y: 0.75)])
        expect(pointer.mouseDragged(to: point(600, 400)), sends: [])
        // Below the picture, along it, and out of the window.
        expect(pointer.mouseDragged(to: point(600, 580)), sends: [.place(x: 0.75, y: 1)])
        expect(pointer.mouseDragged(to: point(200, 560)), sends: [.place(x: 0.25, y: 1)])
        expect(pointer.mouseDragged(to: point(-90, 900)), sends: [.place(x: 0, y: 1)])
        // What only a mouse with no button down does is not taken for it.
        expect(pointer.mouseMoved(to: point(400, 300)), sends: [])
        expect(pointer.mouseLeft(at: point(400, 20)), sends: [])
        #expect(pointer.mouse.held == [.primary])
        expect(pointer.mouseReleased(at: point(-90, 900)), sends: [up(.primary)])
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.mouseMoved(to: point(200, 560)), sends: [])
        expect(pointer.mouseMoved(to: point(400, 300)), sends: [Self.middle])
    }

    @Test(arguments: PointerMode.allCases)
    func aButtonThatGoesDownOnTheBlackDoesNothingUntilItIsUp(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        _ = pointer.mouseMoved(to: point(400, 480))
        _ = pointer.mouseMoved(to: point(400, 560))
        expect(pointer.mousePressed([.primary], at: point(400, 560)), sends: [])
        expect(pointer.mouseDragged(to: point(400, 300)), sends: [])
        // Not even with another button, over the picture.
        expect(pointer.mousePressed([.primary, .secondary], at: point(400, 300)), sends: [])
        expect(pointer.mouseDragged(to: point(410, 300), buttons: [.secondary]), sends: [])
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.mouseReleased(at: point(400, 300)), sends: [])
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.mousePressed([.primary], at: point(400, 300)), sends: [Self.middle, down(.primary)])
    }

    /// iOS may tell of a second button with a touch of its own, or only in
    /// the next movement.
    @Test(arguments: [false, true])
    func aSecondButtonGoesDownAndUpDuringADrag(_ hasItsOwnTouch: Bool) {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.mousePressed([.primary], at: point(400, 300))
        let both: Set<PointerButton> = [.primary, .secondary]
        if hasItsOwnTouch {
            expect(pointer.mousePressed(both, at: point(400, 300)), sends: [down(.secondary)])
        } else {
            expect(pointer.mouseDragged(to: point(400, 300), buttons: both), sends: [down(.secondary)])
        }
        #expect(pointer.mouse.held == both)
        expect(pointer.mouseDragged(to: point(600, 400)), sends: [.place(x: 0.75, y: 0.75)])
        // The first comes up, and the second drags on.
        expect(pointer.mouseDragged(to: point(400, 300), buttons: [.secondary]), sends: [Self.middle, up(.primary)])
        expect(pointer.mouseDragged(to: point(600, 400), buttons: [.secondary]), sends: [.place(x: 0.75, y: 0.75)])
        // It goes down again past the picture's edge, as part of the drag.
        expect(pointer.mouseDragged(to: point(600, 590), buttons: both), sends: [.place(x: 0.75, y: 1), down(.primary)])
        // Both come up at once.
        expect(pointer.mouseReleased(at: point(600, 590)), sends: [up(.primary), up(.secondary)])
        #expect(pointer.mouse.held.isEmpty)
    }

    @Test func aDragItWasNotToldTheBeginningOfDoesNothing() {
        var pointer = Self.pointer(.touch)
        expect(pointer.mouseDragged(to: point(400, 300), buttons: [.primary]), sends: [])
        expect(pointer.mouseReleased(at: point(400, 300)), sends: [])
        #expect(!pointer.mouse.isFollowed)
        expect(pointer.mouseCancelled(), sends: [])
    }

    // MARK: Scrolling

    @Test(arguments: PointerMode.allCases)
    func aScrollMovesWhatTheMousePointsAt(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        pointer.mouseScrollBegan()
        // The Mac takes no scroll before it has been told a place.
        expect(pointer.mouseScrolled(by: point(0, 12), at: point(200, 200)),
               sends: [.place(x: 0.25, y: 0.25), .scroll(right: 0, down: 12)])
        #expect(pointer.mouse.isFollowed)
        expect(pointer.mouseScrolled(by: point(-3, 4.5), at: point(200, 200)), sends: [.scroll(right: -3, down: 4.5)])
        expect(pointer.mouseScrolled(by: .zero, at: point(200, 200)), sends: [])
        // The mouse moves as its wheel turns.
        expect(pointer.mouseScrolled(by: point(0, -8), at: point(400, 300)),
               sends: [Self.middle, .scroll(right: 0, down: -8)])
        // It stops when the fingers do, with nothing to add.
        #expect(pointer.deadline == nil)
    }

    @Test(arguments: PointerMode.allCases)
    func aScrollOnTheBlackDoesNothing(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        _ = pointer.mouseMoved(to: point(400, 480))
        _ = pointer.mouseMoved(to: point(400, 560))
        pointer.mouseScrollBegan()
        expect(pointer.mouseScrolled(by: point(0, 12), at: point(400, 560)), sends: [])
        #expect(!pointer.mouse.isFollowed)
    }

    @Test(arguments: PointerMode.allCases)
    func aScrollDoesNothingWhileAButtonOrAFingerIsDown(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        _ = pointer.mousePressed([.primary], at: point(400, 300))
        pointer.mouseScrollBegan()
        expect(pointer.mouseScrolled(by: point(0, 12), at: point(400, 300)), sends: [])
        #expect(pointer.mouse.held == [.primary])
        _ = pointer.mouseReleased(at: point(400, 300))
        expect(pointer.mouseScrolled(by: point(0, 12), at: point(400, 300)), sends: [.scroll(right: 0, down: 12)])
        _ = pointer.touchBegan(1, at: point(200, 200), time: 0)
        pointer.mouseScrollBegan()
        expect(pointer.mouseScrolled(by: point(0, 12), at: point(400, 300)), sends: [])
    }

    /// The same fingers may go on moving once a sheet lies over the desktop.
    @Test func aScrollThatIsToldToLetGoDoesNothingUntilAnotherBegins() {
        var pointer = Self.pointer(.trackpad)
        pointer.mouseScrollBegan()
        _ = pointer.mouseScrolled(by: point(0, 12), at: point(400, 300))
        expect(pointer.letGo(), sends: [])
        expect(pointer.mouseScrolled(by: point(0, 12), at: point(400, 300)), sends: [])
        #expect(!pointer.mouse.isFollowed)
        pointer.mouseScrollBegan()
        expect(pointer.mouseScrolled(by: point(0, 12), at: point(400, 300)), sends: [.scroll(right: 0, down: 12)])
    }

    // MARK: Pinching

    @Test func aPinchInTouchModeZoomsTheViewAboutTheMouse() throws {
        var pointer = Self.pointer(.touch)
        _ = pointer.mouseMoved(to: point(200, 300))
        pointer.mousePinchBegan(at: point(200, 300))
        pointer.mousePinched(by: 1.6, at: point(200, 300))
        pointer.mousePinched(by: 1.25, at: point(200, 300))
        #expect(abs(pointer.viewport.zoom - 2) < 1e-9)
        // What the mouse points at is still under it.
        let under = try #require(pointer.viewport.place(at: point(200, 300)))
        #expect(abs(under.x - 0.25) < 1e-9 && abs(under.y - 0.5) < 1e-9)
        // The fingers scroll nothing on the Mac as they pinch.
        pointer.mouseScrollBegan()
        expect(pointer.mouseScrolled(by: point(0, 5), at: point(200, 300)), sends: [])
        pointer.mousePinchEnded()
        pointer.mousePinched(by: 2, at: point(200, 300))
        #expect(abs(pointer.viewport.zoom - 2) < 1e-9)
    }

    /// Pinched back near the picture's edge, the picture grows smaller than
    /// where the mouse is before it is whole again.
    @Test func aPinchBackShowsTheWholeDesktopThoughTheMouseIsThenOnTheBlack() {
        var pointer = Self.pointer(.touch)
        pointer.mousePinchBegan(at: point(400, 300))
        pointer.mousePinched(by: 2, at: point(400, 300))
        pointer.mousePinchEnded()
        pointer.mousePinchBegan(at: point(400, 20))
        pointer.mousePinched(by: 0.6, at: point(400, 20))
        #expect(!pointer.viewport.showsAll)
        #expect(!pointer.viewport.shows(at: point(400, 20)))
        pointer.mousePinched(by: 0.6, at: point(400, 20))
        #expect(pointer.viewport.showsAll)
    }

    /// Whether or not the Mac says where its pointer is.
    @Test(arguments: [nil, .shown(PicturePlace(x: 0.5, y: 0.5)), .elsewhere] as [ReportedPointer?])
    func aPinchInTrackpadModeDoesNothing(_ reported: ReportedPointer?) {
        var pointer = Self.pointer(.trackpad)
        if let reported { pointer.pointerReported(reported) }
        pointer.mousePinchBegan(at: point(200, 200))
        pointer.mousePinched(by: 2, at: point(200, 200))
        #expect(pointer.viewport.showsAll)
    }

    @Test func aPinchThatBeginsOnTheBlackOrWithAButtonOrAFingerDownDoesNothing() {
        for start in ["black", "button", "finger"] {
            var pointer = Self.pointer(.touch)
            switch start {
            case "button": _ = pointer.mousePressed([.primary], at: point(400, 300))
            case "finger": _ = pointer.touchBegan(1, at: point(400, 300), time: 0)
            default: break
            }
            pointer.mousePinchBegan(at: start == "black" ? point(400, 40) : point(400, 300))
            pointer.mousePinched(by: 2, at: point(400, 300))
            #expect(pointer.viewport.showsAll, "\(start)")
        }
    }

    @Test func aPinchEndsWhenAButtonOrAFingerGoesDownOrItIsToldToLetGo() {
        let ends: [(inout DesktopPointer) -> Void] = [
            { _ = $0.mousePressed([.primary], at: CGPoint(x: 400, y: 300)) },
            { _ = $0.touchBegan(1, at: CGPoint(x: 400, y: 300), time: 0) },
            { _ = $0.letGo() },
            { _ = $0.mouseCancelled() },
        ]
        for end in ends {
            var pointer = Self.pointer(.touch)
            pointer.mousePinchBegan(at: point(400, 300))
            end(&pointer)
            pointer.mousePinched(by: 2, at: point(400, 300))
            #expect(pointer.viewport.showsAll)
        }
    }

    // MARK: Letting go

    private enum End: CaseIterable {
        case letGo, modeChanges, fingerComesDown, mouseTakenAway
    }

    /// Two buttons are down, and the rest of the drag does nothing until
    /// both are up.
    @Test(arguments: PointerMode.allCases)
    func whateverEndsADragLetsGoOfEveryButton(_ mode: PointerMode) {
        for end in End.allCases {
            var pointer = Self.pointer(mode)
            _ = pointer.mousePressed([.primary], at: point(400, 300))
            _ = pointer.mousePressed([.primary, .middle], at: point(400, 300))
            let released = [up(.primary), up(.middle)]
            switch end {
            case .letGo:
                expect(pointer.letGo(), sends: released)
                expect(pointer.letGo(), sends: [])
            case .modeChanges:
                expect(pointer.switchMode(to: mode), sends: [])
                expect(pointer.switchMode(to: mode == .touch ? .trackpad : .touch), sends: released)
            case .fingerComesDown:
                expect(pointer.touchBegan(1, at: point(200, 200), time: 0), sends: released)
                expect(pointer.touchesCancelled(), sends: [])
            case .mouseTakenAway:
                expect(pointer.mouseCancelled(), sends: released)
                expect(pointer.mouseCancelled(), sends: [])
            }
            #expect(pointer.mouse.held.isEmpty)
            #expect(!pointer.mouse.isFollowed)
            expect(pointer.mouseDragged(to: point(600, 400)), sends: [])
            expect(pointer.mouseDragged(to: point(610, 400), buttons: [.primary]), sends: [])
            expect(pointer.mouseDragged(to: point(620, 400), buttons: [.primary, .middle]), sends: [])
            expect(pointer.mouseReleased(at: point(600, 400)), sends: [])
            // And then it works again.
            expect(pointer.mousePressed([.primary], at: point(200, 200)),
                   sends: [.place(x: 0.25, y: 0.25), down(.primary)])
            expect(pointer.mouseReleased(at: point(200, 200)), sends: [up(.primary)])
        }
    }

    /// The desktop has no size for a moment, as while its window is made
    /// another size.
    @Test func aButtonComesUpThoughThePictureHasNoSize() {
        for isReleased in [true, false] {
            var pointer = Self.pointer(.trackpad)
            _ = pointer.mousePressed([.primary], at: point(400, 300))
            pointer.resize(to: .zero)
            expect(pointer.mouseDragged(to: point(500, 300), buttons: [.primary, .secondary]), sends: [])
            if isReleased {
                expect(pointer.mouseReleased(at: point(500, 300)), sends: [up(.primary)])
            } else {
                expect(pointer.mouseDragged(to: point(500, 300), buttons: [.secondary]), sends: [up(.primary)])
                expect(pointer.mouseReleased(at: point(500, 300)), sends: [])
            }
            #expect(pointer.mouse.held.isEmpty)
        }
    }

    /// A button of the mouse ends what fingers are doing, as another finger
    /// does.
    @Test(arguments: PointerMode.allCases)
    func aMouseButtonEndsAFingersDrag(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        switch mode {
        case .trackpad:
            _ = pointer.touchBegan(1, at: point(100, 200), time: 0)
            _ = pointer.touchEnded(1, time: 0.1)
            _ = pointer.touchBegan(2, at: point(100, 200), time: 0.2)
            _ = pointer.touchMoved(2, to: point(150, 200), time: 1)
        case .touch:
            _ = pointer.touchBegan(2, at: point(100, 200), time: 0)
            _ = pointer.timePassed(0.5)
        }
        #expect(pointer.held == .primary)
        expect(pointer.mousePressed([.primary], at: point(400, 300)), sends: [up(.primary), Self.middle, down(.primary)])
        #expect(pointer.held == nil)
        // The finger does nothing more, and the mouse drags.
        expect(pointer.touchMoved(2, to: point(700, 300), time: 2), sends: [])
        expect(pointer.mouseDragged(to: point(600, 400)), sends: [.place(x: 0.75, y: 0.75)])
        expect(pointer.touchEnded(2, time: 3), sends: [])
        expect(pointer.mouseReleased(at: point(600, 400)), sends: [up(.primary)])
    }

    /// Whatever a mouse and fingers do, in whatever order, no button goes
    /// down twice or comes up without having gone down, and none is down
    /// once both are up or have been told to let go.
    @Test(arguments: PointerMode.allCases)
    func neverLeavesAButtonDown(_ mode: PointerMode) {
        var random = SeededGenerator(seed: mode == .trackpad ? 3 : 5)
        var presses = 0, together = 0
        for _ in 0..<400 {
            var pointer = Self.pointer(mode)
            var fingers: Set<Int> = [], buttons: Set<PointerButton> = [], pressed: Set<PointerButton> = []
            var isPlaced = false, time = 0.0
            func check(_ sent: [PointerInput], _ comment: Comment) {
                for input in sent {
                    // The Mac takes nothing until it has been told a place.
                    if case .place = input { isPlaced = true }
                    #expect(isPlaced, comment)
                    guard case .button(let button, let isPressed) = input else { continue }
                    if isPressed {
                        #expect(pressed.insert(button).inserted, comment)
                        presses += 1
                        if pressed.count > 1 { together += 1 }
                    } else {
                        #expect(pressed.remove(button) != nil, comment)
                    }
                }
                #expect(pointer.mouse.held.union(pointer.held.map { [$0] } ?? []) == pressed, comment)
                #expect(pointer.mouse.held.isEmpty || pointer.held == nil, comment)
                if fingers.isEmpty, buttons.isEmpty { #expect(pressed.isEmpty, comment) }
            }
            for step in 0..<80 {
                time += [0.01, 0.05, 0.2, 0.6].randomElement(using: &random) ?? 0
                let at = CGPoint(x: .random(in: -50...850, using: &random), y: .random(in: -50...650, using: &random))
                let button = PointerButton.allCases.randomElement(using: &random) ?? .primary
                switch Int.random(in: 0..<17, using: &random) {
                case 0...3 where !buttons.contains(button):
                    buttons.insert(button)
                    // A second button may be told of only as the mouse moves.
                    if buttons.count == 1 || Bool.random(using: &random) {
                        check(pointer.mousePressed(buttons, at: at), "pressed")
                    } else {
                        check(pointer.mouseDragged(to: at, buttons: buttons), "pressed as it moved")
                    }
                case 4...6 where buttons.contains(button):
                    buttons.remove(button)
                    if buttons.isEmpty {
                        check(pointer.mouseReleased(at: at), "released")
                    } else {
                        check(pointer.mouseDragged(to: at, buttons: buttons), "one released")
                    }
                case 7...8:
                    check(buttons.isEmpty ? pointer.mouseMoved(to: at) : pointer.mouseDragged(to: at), "moved")
                case 9:
                    check(pointer.mouseLeft(at: at), "left")
                case 10 where fingers.count < 3:
                    fingers.insert(step + 100)
                    check(pointer.touchBegan(step + 100, at: at, time: time), "finger down")
                case 11:
                    if let finger = fingers.sorted().first { check(pointer.touchMoved(finger, to: at, time: time), "finger") }
                case 12:
                    if let finger = fingers.sorted().first {
                        fingers.remove(finger)
                        check(pointer.touchEnded(finger, time: time), "finger up")
                    }
                case 13:
                    check(pointer.timePassed(time), "time")
                case 14 where step % 3 == 0:
                    check(Bool.random(using: &random) ? pointer.letGo()
                        : pointer.switchMode(to: pointer.mode == .trackpad ? .touch : .trackpad), "let go")
                    #expect(pressed.isEmpty)
                case 15 where step % 3 == 0:
                    buttons = []
                    check(pointer.mouseCancelled(), "taken away")
                case 16 where step.isMultiple(of: 2):
                    pointer.mousePinchBegan(at: at)
                    pointer.mousePinched(by: 1.3, at: at)
                    if step.isMultiple(of: 4) { pointer.mousePinchEnded() }
                case 16:
                    pointer.mouseScrollBegan()
                    check(pointer.mouseScrolled(by: CGPoint(x: 0, y: 5), at: at), "scrolled")
                default:
                    break
                }
            }
            if !buttons.isEmpty {
                buttons = []
                check(pointer.mouseReleased(at: point(400, 300)), "last")
            }
            for finger in fingers.sorted() {
                fingers.remove(finger)
                check(pointer.touchEnded(finger, time: time + 1), "last finger")
            }
            #expect(pressed.isEmpty)
        }
        // The made-up mouse did press buttons, some of them together, or
        // this showed nothing.
        #expect(presses > 500)
        #expect(together > 50)
    }
}
