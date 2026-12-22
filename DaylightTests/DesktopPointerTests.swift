import CoreGraphics
import Foundation
import Testing
@testable import Daylight

/// What touches do in each pointer mode, as Touch Controls says, from
/// made-up touches and times.
struct DesktopPointerTests {
    /// A picture that fills its space, so that a point's place is easy to
    /// see: 800 points across and 400 down.
    private static let space = CGSize(width: 800, height: 400)
    private static let picture = CGSize(width: 1600, height: 800)

    private static func pointer(_ mode: PointerMode, in space: CGSize = space) -> DesktopPointer {
        DesktopPointer(mode: mode, viewport: DesktopViewport(picture: picture, in: space))
    }

    private static let click: [PointerInput] = [.button(.primary, pressed: true), .button(.primary, pressed: false)]
    private static let rightClick: [PointerInput] = [.button(.secondary, pressed: true),
                                                     .button(.secondary, pressed: false)]
    private static let middle = PointerInput.place(x: 0.5, y: 0.5)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: Trackpad mode

    @Test func aFingerMovesThePointerFromWhereItIs() {
        var pointer = Self.pointer(.trackpad)
        expect(pointer.touchBegan(1, at: point(700, 50), time: 0), sends: [])
        // Nothing until it has moved for certain.
        expect(pointer.touchMoved(1, to: point(706, 50), time: 0.1), sends: [])
        expect(pointer.touchMoved(1, to: point(711, 50), time: 0.2), sends: [])
        // Then as far as the finger goes from there, wherever the finger is.
        expect(pointer.touchMoved(1, to: point(731, 50), time: 0.7), sends: [.place(x: 0.525, y: 0.5)])
        expect(pointer.touchMoved(1, to: point(731, 10), time: 1.2), sends: [.place(x: 0.525, y: 0.4)])
        expect(pointer.touchEnded(1, time: 1.3), sends: [])
        expect(pointer.place, is: PicturePlace(x: 0.525, y: 0.4))
        #expect(pointer.held == nil)

        // The next stroke goes on from where the pointer was left.
        _ = pointer.touchBegan(2, at: point(100, 300), time: 5)
        _ = pointer.touchMoved(2, to: point(100, 320), time: 5.5)
        expect(pointer.touchMoved(2, to: point(60, 320), time: 6), sends: [.place(x: 0.475, y: 0.4)])
        expect(pointer.touchEnded(2, time: 6.1), sends: [])
    }

    @Test func aQuickFingerMovesThePointerFarther() {
        #expect(DesktopPointer.gain(atSpeed: 0) == 1)
        #expect(DesktopPointer.gain(atSpeed: 150) == 1)
        #expect(DesktopPointer.gain(atSpeed: 825) == 2)
        #expect(DesktopPointer.gain(atSpeed: 1500) == 3)
        #expect(DesktopPointer.gain(atSpeed: 90_000) == 3)
        #expect(DesktopPointer.gain(atSpeed: .infinity) == 1)
        #expect(DesktopPointer.gain(atSpeed: .nan) == 1)

        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 200), time: 0)
        _ = pointer.touchMoved(1, to: point(120, 200), time: 0.01)
        // 30 points in a fiftieth of a second is 1500 a second.
        expect(pointer.touchMoved(1, to: point(150, 200), time: 0.03), sends: [.place(x: 0.5 + 90.0 / 800, y: 0.5)])
        // Two touches told of at the same moment move it as a slow one.
        expect(pointer.touchMoved(1, to: point(158, 200), time: 0.03), sends: [.place(x: 0.5 + 98.0 / 800, y: 0.5)])
    }

    @Test func thePointerStopsAtTheEdgesOfThePicture() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        _ = pointer.touchMoved(1, to: point(120, 100), time: 1)
        expect(pointer.touchMoved(1, to: point(720, 600), time: 30), sends: [.place(x: 1, y: 1)])
        // And says nothing more while it is held there.
        expect(pointer.touchMoved(1, to: point(780, 700), time: 31), sends: [])
        expect(pointer.touchMoved(1, to: point(380, 700), time: 40), sends: [.place(x: 0.5, y: 1)])
        expect(pointer.touchMoved(1, to: point(-800, -900), time: 41), sends: [.place(x: 0, y: 0)])
    }

    @Test func aTapClicksWhereThePointerIs() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(20, 380), time: 0)
        // A finger rolls a little as it taps.
        expect(pointer.touchMoved(1, to: point(26, 384), time: 0.05), sends: [])
        expect(pointer.touchEnded(1, time: 0.1), sends: [Self.middle] + Self.click)
        #expect(pointer.held == nil)
    }

    @Test func aFingerThatRestsAndLiftsDoesNothing() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(20, 380), time: 0)
        #expect(pointer.deadline == nil)
        expect(pointer.touchEnded(1, time: 0.5), sends: [])
        // Nor does the next touch go on from it.
        _ = pointer.touchBegan(2, at: point(20, 380), time: 0.6)
        #expect(pointer.deadline == nil)
        expect(pointer.touchEnded(2, time: 0.7), sends: [Self.middle] + Self.click)
    }

    @Test func aTapWithTwoFingersRightClicksWhereThePointerIs() {
        var pointer = Self.pointer(.trackpad)
        expect(pointer.touchBegan(1, at: point(300, 100), time: 0), sends: [])
        expect(pointer.touchBegan(2, at: point(380, 120), time: 0.04), sends: [])
        expect(pointer.touchMoved(2, to: point(384, 122), time: 0.08), sends: [])
        expect(pointer.touchEnded(1, time: 0.15), sends: [Self.middle] + Self.rightClick)
        // The finger that lifts last adds nothing.
        expect(pointer.touchMoved(2, to: point(500, 300), time: 0.2), sends: [])
        expect(pointer.touchEnded(2, time: 0.25), sends: [])
        // Two fingers that rest and lift do nothing.
        _ = pointer.touchBegan(3, at: point(300, 100), time: 1)
        _ = pointer.touchBegan(4, at: point(380, 120), time: 1.1)
        expect(pointer.touchEnded(4, time: 1.5), sends: [])
        expect(pointer.touchEnded(3, time: 1.6), sends: [])
    }

    @Test func twoFingersThatDragScrollWhatIsUnderThePointer() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(300, 100), time: 0)
        _ = pointer.touchBegan(2, at: point(380, 100), time: 0.02)
        expect(pointer.touchesMoved([1: point(300, 108), 2: point(380, 108)], time: 0.05), sends: [])
        // Once they have moved for certain, the Mac is told where the
        // pointer is, and then how far they go from there.
        expect(pointer.touchesMoved([1: point(300, 122), 2: point(380, 122)], time: 0.1), sends: [Self.middle])
        expect(pointer.touchesMoved([1: point(290, 102), 2: point(370, 102)], time: 0.2),
               sends: [.scroll(right: -10, down: -20)])
        // One finger that moves alone carries their middle half as far.
        expect(pointer.touchMoved(2, to: point(370, 112), time: 0.3), sends: [.scroll(right: 0, down: 5)])
        // Fingers that don't move say nothing.
        expect(pointer.touchesMoved([1: point(290, 102), 2: point(370, 112)], time: 0.4), sends: [])
        expect(pointer.touchEnded(1, time: 0.5), sends: [])
        // The one left doesn't move the pointer.
        expect(pointer.touchMoved(2, to: point(100, 300), time: 0.6), sends: [])
        expect(pointer.touchEnded(2, time: 0.7), sends: [])
        expect(pointer.place, is: PicturePlace(x: 0.5, y: 0.5))
    }

    /// Fingers one above the other close on each other for a moment if
    /// only one is seen to move. Told of together, they scroll.
    @Test(arguments: PointerMode.allCases)
    func twoFingersThatMoveAsOneScrollHoweverTheyLie(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        _ = pointer.touchBegan(1, at: point(400, 100), time: 0)
        _ = pointer.touchBegan(2, at: point(400, 180), time: 0)
        expect(pointer.touchesMoved([1: point(400, 130), 2: point(400, 210)], time: 0.1),
               sends: [mode == .trackpad ? Self.middle : .place(x: 0.5, y: 0.35)])
        expect(pointer.touchesMoved([1: point(400, 150), 2: point(400, 230)], time: 0.2),
               sends: [.scroll(right: 0, down: 20)])
        #expect(pointer.viewport.showsAll)
    }

    @Test func aDoubleTapAndHoldDragsUntilTheFingerLifts() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        expect(pointer.touchEnded(1, time: 0.1), sends: [Self.middle] + Self.click)
        expect(pointer.touchBegan(2, at: point(104, 98), time: 0.25), sends: [])
        // The button goes down once the finger has stayed a moment.
        #expect(pointer.deadline == 0.4)
        expect(pointer.timePassed(0.39), sends: [])
        expect(pointer.timePassed(0.4), sends: [Self.middle, .button(.primary, pressed: true)])
        #expect(pointer.held == .primary)
        #expect(pointer.deadline == nil)
        expect(pointer.timePassed(5), sends: [])
        // Then move.
        expect(pointer.touchMoved(2, to: point(120, 98), time: 6), sends: [])
        expect(pointer.touchMoved(2, to: point(160, 138), time: 7), sends: [.place(x: 0.55, y: 0.6)])
        expect(pointer.touchEnded(2, time: 8), sends: [.button(.primary, pressed: false)])
        #expect(pointer.held == nil)
        // A tap after a drag is one click, not the second of two.
        _ = pointer.touchBegan(3, at: point(100, 100), time: 8.1)
        #expect(pointer.deadline == nil)
        expect(pointer.touchEnded(3, time: 8.2), sends: [.place(x: 0.55, y: 0.6)] + Self.click)
    }

    @Test func aDoubleTapThatMovesAtOnceDragsFromThere() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        _ = pointer.touchEnded(1, time: 0.1)
        _ = pointer.touchBegan(2, at: point(100, 100), time: 0.2)
        // It moves before the button would have gone down.
        expect(pointer.touchMoved(2, to: point(100, 115), time: 0.25),
               sends: [Self.middle, .button(.primary, pressed: true)])
        expect(pointer.touchMoved(2, to: point(100, 135), time: 1.25), sends: [.place(x: 0.5, y: 0.55)])
        expect(pointer.touchEnded(2, time: 2), sends: [.button(.primary, pressed: false)])
    }

    @Test func tapsOneAfterAnotherClickEachTime() {
        var pointer = Self.pointer(.trackpad)
        var sent: [PointerInput] = []
        for tap in 0..<3 {
            let time = Double(tap) * 0.2
            sent += pointer.touchBegan(tap, at: point(100, 100), time: time)
            sent += pointer.touchEnded(tap, time: time + 0.08)
        }
        // The Mac counts clicks close together as a double or triple click.
        expect(sent, sends: [Self.middle] + Self.click + [Self.middle] + Self.click + [Self.middle] + Self.click)
        #expect(pointer.held == nil)
        // A second tap that stays a while still clicks once, and lets go.
        _ = pointer.touchBegan(7, at: point(100, 100), time: 0.6)
        expect(pointer.touchEnded(7, time: 0.9), sends: [Self.middle] + Self.click)
    }

    /// A tap and then a tap with two fingers is a click and a right-click,
    /// with no drag between them.
    @Test func aSecondFingerSoonAfterATapMakesItATwoFingerTap() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        _ = pointer.touchEnded(1, time: 0.1)
        expect(pointer.touchBegan(2, at: point(100, 100), time: 0.2), sends: [])
        expect(pointer.touchBegan(3, at: point(180, 100), time: 0.26), sends: [])
        #expect(pointer.deadline == nil)
        expect(pointer.touchEnded(2, time: 0.33), sends: [Self.middle] + Self.rightClick)
        expect(pointer.touchEnded(3, time: 0.35), sends: [])
    }

    @Test func aPinchEnlargesTheViewAboutThePointerAndTheViewFollowsIt() {
        var pointer = Self.pointer(.trackpad)
        // The pointer goes up and to the left.
        _ = pointer.touchBegan(1, at: point(400, 200), time: 0)
        _ = pointer.touchMoved(1, to: point(380, 200), time: 1)
        expect(pointer.touchMoved(1, to: point(180, 100), time: 9), sends: [.place(x: 0.25, y: 0.25)])
        _ = pointer.touchEnded(1, time: 10)

        // Two fingers part, far from it.
        _ = pointer.touchBegan(2, at: point(500, 300), time: 11)
        _ = pointer.touchBegan(3, at: point(600, 300), time: 11)
        expect(pointer.touchMoved(3, to: point(620, 300), time: 11.1), sends: [])
        expect(pointer.touchMoved(3, to: point(740, 300), time: 11.2), sends: [])
        expectNear(pointer.viewport.zoom, 2)
        // What was under the pointer is still under it.
        expect(pointer.viewport.point(of: pointer.place), is: point(200, 100))
        expect(pointer.viewport.frame, is: CGRect(x: -200, y: -100, width: 1600, height: 800))
        _ = pointer.touchEnded(2, time: 12)
        _ = pointer.touchEnded(3, time: 12)

        // The pointer goes right, out of what shows, and the view follows:
        // a stroke goes half as far on a view twice as large.
        _ = pointer.touchBegan(4, at: point(100, 100), time: 13)
        _ = pointer.touchMoved(4, to: point(120, 100), time: 14)
        expect(pointer.touchMoved(4, to: point(1080, 100), time: 40), sends: [.place(x: 0.85, y: 0.25)])
        // 48 points from the right edge, where it stopped following.
        expect(pointer.viewport.point(of: pointer.place), is: point(752, 100))
        _ = pointer.touchEnded(4, time: 41)

        // Pinching back shows the whole desktop.
        _ = pointer.touchBegan(5, at: point(200, 300), time: 50)
        _ = pointer.touchBegan(6, at: point(600, 300), time: 50)
        _ = pointer.touchMoved(6, to: point(580, 300), time: 50.1)
        _ = pointer.touchMoved(6, to: point(210, 300), time: 50.2)
        #expect(pointer.viewport.showsAll)
        #expect(pointer.viewport.frame == CGRect(x: 0, y: 0, width: 800, height: 400))
    }

    /// The Mac doesn't say where its pointer is, so the phone says where.
    @Test func thePointerGoesToTheMiddleWhenTheDesktopOpensInTrackpadMode() {
        var pointer = Self.pointer(.trackpad)
        #expect(!pointer.isPlaced)
        expect(pointer.opened(), sends: [Self.middle])
        #expect(pointer.isPlaced)
        // Only once.
        expect(pointer.opened(), sends: [])

        // Touch mode puts the pointer where a finger is, and not before.
        var touch = Self.pointer(.touch)
        expect(touch.opened(), sends: [])
        #expect(!touch.isPlaced)
        // Trackpad mode then starts where the pointer is.
        expect(touch.switchMode(to: .trackpad), sends: [Self.middle])
        expect(touch.switchMode(to: .touch), sends: [])
        _ = touch.touchBegan(1, at: point(200, 300), time: 0)
        expect(touch.touchEnded(1, time: 0.1), sends: [.place(x: 0.25, y: 0.75)] + Self.click)
        expect(touch.switchMode(to: .trackpad), sends: [])
        _ = touch.touchBegan(2, at: point(600, 100), time: 1)
        expect(touch.touchEnded(2, time: 1.1), sends: [.place(x: 0.25, y: 0.75)] + Self.click)
    }

    @Test func aPinchedViewStillShowsThePointerWhenTheSpaceChanges() throws {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(400, 200), time: 0)
        _ = pointer.touchMoved(1, to: point(420, 200), time: 1)
        expect(pointer.touchMoved(1, to: point(740, 360), time: 9), sends: [.place(x: 0.9, y: 0.9)])
        _ = pointer.touchEnded(1, time: 10)
        _ = pointer.touchBegan(2, at: point(300, 200), time: 11)
        _ = pointer.touchBegan(3, at: point(400, 200), time: 11)
        _ = pointer.touchMoved(3, to: point(420, 200), time: 11.1)
        _ = pointer.touchMoved(3, to: point(660, 200), time: 11.2)
        expectNear(pointer.viewport.zoom, 3)
        _ = pointer.touchEnded(2, time: 12)
        _ = pointer.touchEnded(3, time: 12)

        // The keyboard comes up, the device turns, a window is made narrow.
        for space in [CGSize(width: 800, height: 150), CGSize(width: 400, height: 800), CGSize(width: 320, height: 300)] {
            pointer.resize(to: space)
            let shown = try #require(pointer.viewport.point(of: pointer.place))
            #expect((0...space.width).contains(shown.x) && (0...space.height).contains(shown.y), "\(space)")
        }
        // Touch mode has no pointer to keep in sight: the view only keeps
        // what was in its middle, as far as the picture's edges allow.
        var touch = Self.pointer(.touch)
        _ = touch.touchBegan(1, at: point(300, 200), time: 0)
        _ = touch.touchBegan(2, at: point(400, 200), time: 0)
        _ = touch.touchMoved(2, to: point(420, 200), time: 0.1)
        _ = touch.touchMoved(2, to: point(660, 200), time: 0.2)
        var settled = touch.viewport
        settled.resize(to: CGSize(width: 800, height: 150))
        touch.resize(to: CGSize(width: 800, height: 150))
        #expect(touch.viewport == settled)
    }

    // MARK: Touch mode

    @Test func aTapClicksWhereItLands() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(200, 300), time: 0)
        expect(pointer.touchMoved(1, to: point(204, 296), time: 0.05), sends: [])
        expect(pointer.touchEnded(1, time: 0.1), sends: [.place(x: 0.25, y: 0.75)] + Self.click)
        expect(pointer.place, is: PicturePlace(x: 0.25, y: 0.75))
        // Taps soon after one another click where each lands.
        _ = pointer.touchBegan(2, at: point(600, 100), time: 0.2)
        #expect(pointer.deadline == 0.7)
        expect(pointer.touchEnded(2, time: 0.3), sends: [.place(x: 0.75, y: 0.25)] + Self.click)
    }

    @Test func aTapOnTheBlackBesideThePictureDoesNothing() {
        // The picture is 800 by 400, with 100 of black above and below.
        var pointer = Self.pointer(.touch, in: CGSize(width: 800, height: 600))
        _ = pointer.touchBegan(1, at: point(400, 50), time: 0)
        expect(pointer.touchEnded(1, time: 0.1), sends: [])
        _ = pointer.touchBegan(2, at: point(400, 100), time: 1)
        expect(pointer.touchEnded(2, time: 1.1), sends: [.place(x: 0.5, y: 0)] + Self.click)
        // Nor does a hold there, or a tap with two fingers.
        _ = pointer.touchBegan(3, at: point(400, 550), time: 2)
        expect(pointer.timePassed(2.5), sends: [])
        expect(pointer.touchMoved(3, to: point(400, 300), time: 3), sends: [])
        expect(pointer.touchEnded(3, time: 4), sends: [])
        _ = pointer.touchBegan(4, at: point(380, 50), time: 5)
        _ = pointer.touchBegan(5, at: point(420, 50), time: 5)
        expect(pointer.touchEnded(4, time: 5.1), sends: [])
        expect(pointer.touchEnded(5, time: 5.1), sends: [])
        #expect(pointer.held == nil)
    }

    @Test func aTapWithTwoFingersRightClicksBetweenThem() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(180, 100), time: 0)
        _ = pointer.touchBegan(2, at: point(220, 140), time: 0.03)
        expect(pointer.touchEnded(2, time: 0.12), sends: [.place(x: 0.25, y: 0.3)] + Self.rightClick)
        expect(pointer.touchEnded(1, time: 0.14), sends: [])
    }

    @Test func twoFingersThatDragScrollWhatIsUnderThem() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(560, 100), time: 0)
        _ = pointer.touchBegan(2, at: point(640, 100), time: 0)
        // The pointer goes under the fingers, and then the Mac scrolls.
        expect(pointer.touchesMoved([1: point(560, 115), 2: point(640, 115)], time: 0.1),
               sends: [.place(x: 0.75, y: 0.25)])
        expect(pointer.touchesMoved([1: point(560, 130), 2: point(640, 130)], time: 0.2),
               sends: [.scroll(right: 0, down: 15)])
        expect(pointer.touchMoved(1, to: point(540, 130), time: 0.3), sends: [.scroll(right: -10, down: 0)])
        expect(pointer.touchEnded(1, time: 0.4), sends: [])
        expect(pointer.touchEnded(2, time: 0.4), sends: [])

        // Not on the black beside the picture.
        var beside = Self.pointer(.touch, in: CGSize(width: 800, height: 600))
        _ = beside.touchBegan(1, at: point(560, 20), time: 0)
        _ = beside.touchBegan(2, at: point(640, 20), time: 0)
        expect(beside.touchesMoved([1: point(560, 300), 2: point(640, 300)], time: 0.1), sends: [])
        expect(beside.touchesMoved([1: point(560, 400), 2: point(640, 400)], time: 0.2), sends: [])
        #expect(!beside.isPlaced)
    }

    @Test func aTouchThatHoldsDragsWhenItMoves() {
        var pointer = Self.pointer(.touch)
        expect(pointer.touchBegan(1, at: point(200, 100), time: 10), sends: [])
        #expect(pointer.deadline == 10.5)
        expect(pointer.timePassed(10.49), sends: [])
        expect(pointer.timePassed(10.5), sends: [.place(x: 0.25, y: 0.25), .button(.primary, pressed: true)])
        #expect(pointer.deadline == nil)
        #expect(pointer.held == .primary)
        expect(pointer.touchMoved(1, to: point(204, 100), time: 11), sends: [.place(x: 0.255, y: 0.25)])
        expect(pointer.touchMoved(1, to: point(600, 300), time: 12), sends: [.place(x: 0.75, y: 0.75)])
        // Past the picture's edge, the pointer waits on the edge.
        expect(pointer.touchMoved(1, to: point(900, 300), time: 13), sends: [.place(x: 1, y: 0.75)])
        expect(pointer.touchMoved(1, to: point(950, 300), time: 13.5), sends: [])
        expect(pointer.touchEnded(1, time: 14), sends: [.button(.primary, pressed: false)])
        #expect(pointer.held == nil)
    }

    /// The view may hear of the lift before its timer says the time.
    @Test func aTouchThatHoldsAndLiftsClicksThoughNobodySaidTheTime() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(200, 100), time: 0)
        expect(pointer.touchEnded(1, time: 0.8), sends: [.place(x: 0.25, y: 0.25)] + Self.click)
        // And one that moves then, drags.
        _ = pointer.touchBegan(2, at: point(200, 100), time: 2)
        expect(pointer.touchMoved(2, to: point(400, 100), time: 2.9),
               sends: [.place(x: 0.25, y: 0.25), .button(.primary, pressed: true), .place(x: 0.5, y: 0.25)])
        expect(pointer.touchEnded(2, time: 3), sends: [.button(.primary, pressed: false)])
    }

    @Test func aFingerThatSlidesDoesNothing() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(200, 100), time: 0)
        expect(pointer.touchMoved(1, to: point(260, 100), time: 0.1), sends: [])
        #expect(pointer.deadline == nil)
        expect(pointer.timePassed(2), sends: [])
        expect(pointer.touchMoved(1, to: point(200, 100), time: 3), sends: [])
        expect(pointer.touchEnded(1, time: 4), sends: [])
        #expect(!pointer.isPlaced)
    }

    @Test func aPinchEnlargesTheViewUnderTheFingersAndPinchingBackShowsTheWholeDesktop() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(150, 100), time: 0)
        _ = pointer.touchBegan(2, at: point(250, 100), time: 0)
        expect(pointer.touchesMoved([1: point(140, 100), 2: point(260, 100)], time: 0.1), sends: [])
        // The fingers are now 120 apart, and part to 240 about (200, 100).
        expect(pointer.touchesMoved([1: point(80, 100), 2: point(320, 100)], time: 0.2), sends: [])
        expectNear(pointer.viewport.zoom, 2)
        expect(pointer.viewport.place(at: point(200, 100)), is: PicturePlace(x: 0.25, y: 0.25))
        // They move together, and the picture goes with them.
        expect(pointer.touchesMoved([1: point(180, 150), 2: point(420, 150)], time: 0.3), sends: [])
        expectNear(pointer.viewport.zoom, 2)
        expect(pointer.viewport.place(at: point(300, 150)), is: PicturePlace(x: 0.25, y: 0.25))
        _ = pointer.touchEnded(1, time: 0.4)
        _ = pointer.touchEnded(2, time: 0.4)
        // None of that moved the Mac's pointer.
        #expect(!pointer.isPlaced)

        // A tap now clicks what shows under it.
        _ = pointer.touchBegan(3, at: point(300, 150), time: 1)
        expect(pointer.touchEnded(3, time: 1.1), sends: [.place(x: 0.25, y: 0.25)] + Self.click)

        _ = pointer.touchBegan(4, at: point(100, 200), time: 2)
        _ = pointer.touchBegan(5, at: point(700, 200), time: 2)
        _ = pointer.touchMoved(5, to: point(680, 200), time: 2.1)
        _ = pointer.touchMoved(5, to: point(150, 200), time: 2.2)
        #expect(pointer.viewport.showsAll)
        #expect(pointer.viewport.frame == CGRect(x: 0, y: 0, width: 800, height: 400))
        expect(pointer.touchEnded(4, time: 2.3), sends: [])
        expect(pointer.touchEnded(5, time: 2.3), sends: [])
    }

    // MARK: Letting go

    /// A drag under way, with finger 2.
    private static func dragging(_ mode: PointerMode) -> DesktopPointer {
        var pointer = pointer(mode)
        switch mode {
        case .trackpad:
            _ = pointer.touchBegan(1, at: CGPoint(x: 100, y: 100), time: 0)
            _ = pointer.touchEnded(1, time: 0.1)
            _ = pointer.touchBegan(2, at: CGPoint(x: 100, y: 100), time: 0.2)
            _ = pointer.touchMoved(2, to: CGPoint(x: 150, y: 100), time: 1)
        case .touch:
            _ = pointer.touchBegan(2, at: CGPoint(x: 100, y: 100), time: 0)
            _ = pointer.timePassed(0.5)
        }
        precondition(pointer.held == .primary)
        return pointer
    }

    /// A tap of finger 5 clicks where the pointer was left: nothing of the
    /// touches before is remembered.
    private func expectStartsAfresh(_ pointer: inout DesktopPointer,
                                    sourceLocation: SourceLocation = #_sourceLocation) {
        let place = pointer.place
        _ = pointer.touchBegan(5, at: pointer.viewport.point(of: place) ?? .zero, time: 10)
        expect(pointer.touchEnded(5, time: 10.1), sends: [.place(x: place.x, y: place.y)] + Self.click,
               sourceLocation: sourceLocation)
    }

    @Test(arguments: PointerMode.allCases)
    func aDragEndsWhenAnotherFingerJoinsIt(_ mode: PointerMode) {
        var pointer = Self.dragging(mode)
        expect(pointer.touchBegan(3, at: point(300, 300), time: 2), sends: [.button(.primary, pressed: false)])
        #expect(pointer.held == nil)
        // Neither finger does anything more.
        expect(pointer.touchMoved(2, to: point(400, 300), time: 3), sends: [])
        expect(pointer.touchMoved(3, to: point(500, 300), time: 3), sends: [])
        expect(pointer.touchEnded(2, time: 4), sends: [])
        expect(pointer.touchEnded(3, time: 4), sends: [])
        #expect(pointer.deadline == nil)
        expectStartsAfresh(&pointer)
    }

    @Test(arguments: PointerMode.allCases)
    func aDragEndsWhenTheSystemTakesTheTouchesAway(_ mode: PointerMode) {
        var pointer = Self.dragging(mode)
        expect(pointer.touchesCancelled(), sends: [.button(.primary, pressed: false)])
        #expect(pointer.held == nil)
        expect(pointer.touchesCancelled(), sends: [])
        expectStartsAfresh(&pointer)
    }

    /// A sheet opens, the app leaves the front, or the desktop closes.
    @Test(arguments: PointerMode.allCases)
    func aDragEndsWhenToldToLetGo(_ mode: PointerMode) {
        var pointer = Self.dragging(mode)
        expect(pointer.letGo(), sends: [.button(.primary, pressed: false)])
        expect(pointer.letGo(), sends: [])
        #expect(pointer.held == nil)
        // The finger that is still down does nothing more.
        expect(pointer.touchMoved(2, to: point(700, 300), time: 3), sends: [])
        expect(pointer.timePassed(4), sends: [])
        expect(pointer.touchEnded(2, time: 5), sends: [])
        expectStartsAfresh(&pointer)
    }

    @Test(arguments: PointerMode.allCases)
    func aDragEndsWhenThePointerModeChanges(_ mode: PointerMode) {
        var pointer = Self.dragging(mode)
        let other: PointerMode = mode == .trackpad ? .touch : .trackpad
        expect(pointer.switchMode(to: mode), sends: [])
        #expect(pointer.held == .primary)
        expect(pointer.switchMode(to: other), sends: [.button(.primary, pressed: false)])
        #expect(pointer.mode == other)
        expect(pointer.touchMoved(2, to: point(700, 300), time: 3), sends: [])
        expect(pointer.touchEnded(2, time: 5), sends: [])
    }

    @Test(arguments: PointerMode.allCases)
    func threeFingersDoNothing(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        var sent: [PointerInput] = []
        for finger in 1...3 { sent += pointer.touchBegan(finger, at: point(CGFloat(finger) * 100, 100), time: 0) }
        for finger in 1...3 { sent += pointer.touchMoved(finger, to: point(CGFloat(finger) * 100, 300), time: 0.2) }
        sent += pointer.timePassed(1)
        for finger in 1...3 { sent += pointer.touchEnded(finger, time: 1.2) }
        #expect(sent == [])
        #expect(pointer.viewport.showsAll)
        expectStartsAfresh(&pointer)
    }

    @Test(arguments: PointerMode.allCases)
    func touchesItWasNotToldOfDoNothing(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        expect(pointer.touchMoved(9, to: point(300, 300), time: 0), sends: [])
        expect(pointer.touchEnded(9, time: 0.1), sends: [])
        _ = pointer.touchBegan(1, at: point(400, 200), time: 1)
        expect(pointer.touchMoved(9, to: point(300, 300), time: 1.02), sends: [])
        expect(pointer.touchEnded(9, time: 1.05), sends: [])
        expect(pointer.touchEnded(1, time: 1.1), sends: [Self.middle] + Self.click)
    }

    /// Whatever fingers do, in whatever order, each press is let go of
    /// before the next, and nothing is held once the last finger has
    /// lifted or the pointer was told to let go.
    @Test(arguments: PointerMode.allCases)
    func neverLeavesAButtonDown(_ mode: PointerMode) {
        var random = SeededGenerator(seed: mode == .trackpad ? 7 : 11)
        var presses = 0
        for _ in 0..<300 {
            var pointer = Self.pointer(mode, in: CGSize(width: 800, height: 600))
            var down: Set<Int> = []
            var pressed: PointerButton?
            var time = 0.0
            func check(_ sent: [PointerInput], _ comment: Comment) {
                for input in sent {
                    guard case .button(let button, let isPressed) = input else { continue }
                    if isPressed {
                        #expect(pressed == nil, comment)
                        pressed = button
                        presses += 1
                    } else {
                        #expect(pressed == button, comment)
                        pressed = nil
                    }
                }
                #expect(pointer.held == pressed, comment)
            }
            for step in 0..<60 {
                time += [0.01, 0.05, 0.2, 0.6].randomElement(using: &random) ?? 0
                let point = CGPoint(x: .random(in: 0...800, using: &random), y: .random(in: 0...600, using: &random))
                let near = down.sorted().randomElement(using: &random)
                switch Int.random(in: 0..<12, using: &random) {
                case 0...2 where down.count < 4:
                    let finger = step + 100
                    down.insert(finger)
                    check(pointer.touchBegan(finger, at: point, time: time), "began")
                case 3...5:
                    if let near { check(pointer.touchMoved(near, to: point, time: time), "moved") }
                case 6:
                    // Every finger moves at once, by the same amount.
                    let points = Dictionary(uniqueKeysWithValues: down.map { ($0, point) })
                    check(pointer.touchesMoved(points, time: time), "all moved")
                case 7...8:
                    if let near {
                        down.remove(near)
                        check(pointer.touchEnded(near, time: time), "ended")
                        if down.isEmpty { #expect(pressed == nil, "all lifted") }
                    }
                case 9:
                    check(pointer.timePassed(time), "time")
                case 10:
                    check(pointer.letGo(), "let go")
                    #expect(pressed == nil)
                default:
                    if Bool.random(using: &random) {
                        down = []
                        check(pointer.touchesCancelled(), "cancelled")
                    } else {
                        check(pointer.switchMode(to: pointer.mode == .trackpad ? .touch : .trackpad), "mode")
                    }
                    #expect(pressed == nil)
                }
            }
            for finger in down.sorted() { check(pointer.touchEnded(finger, time: time + 1), "last") }
            #expect(pressed == nil)
            #expect(pointer.held == nil)
        }
        // The made-up touches did press buttons, or this showed nothing.
        #expect(presses > 100)
    }
}

// MARK: Comparing

/// Places and amounts are worked out with division, so they are compared
/// to within a millionth.
private func near(_ one: Double, _ other: Double) -> Bool { abs(one - other) < 1e-6 }

private func near(_ sent: PointerInput, _ expected: PointerInput) -> Bool {
    switch (sent, expected) {
    case (.move(let a, let b), .move(let c, let d)), (.place(let a, let b), .place(let c, let d)),
         (.scroll(let a, let b), .scroll(let c, let d)), (.scrollNotches(let a, let b), .scrollNotches(let c, let d)):
        near(a, c) && near(b, d)
    default:
        sent == expected
    }
}

func expect(_ sent: [PointerInput], sends expected: [PointerInput], sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(sent.count == expected.count && zip(sent, expected).allSatisfy(near), "sent \(sent), not \(expected)",
            sourceLocation: sourceLocation)
}

func expect(_ place: PicturePlace?, is expected: PicturePlace, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(place.map { near($0.x, expected.x) && near($0.y, expected.y) } ?? false, "\(String(describing: place))",
            sourceLocation: sourceLocation)
}

func expect(_ point: CGPoint?, is expected: CGPoint, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(point.map { near($0.x, expected.x) && near($0.y, expected.y) } ?? false, "\(String(describing: point))",
            sourceLocation: sourceLocation)
}

func expect(_ frame: CGRect?, is expected: CGRect, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(frame.map { near($0.minX, expected.minX) && near($0.minY, expected.minY)
                && near($0.width, expected.width) && near($0.height, expected.height) } ?? false,
            "\(String(describing: frame))", sourceLocation: sourceLocation)
}

func expectNear(_ value: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(near(value, expected), "\(value)", sourceLocation: sourceLocation)
}

/// Numbers that look random and are the same every run.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
