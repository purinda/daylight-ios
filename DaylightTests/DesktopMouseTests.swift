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
}
