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

    @Test func crossingTheTapRadiusSendsOnlyTheExcessImmediately() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        expect(pointer.touchMoved(1, to: point(109, 100), time: 0.1), sends: [])
        expect(pointer.touchMoved(1, to: point(119, 100), time: 0.2),
               sends: [Self.middle, .move(right: 9, down: 0)])
        expect(pointer.touchMoved(1, to: point(120, 100), time: 0.3), sends: [.move(right: 1, down: 0)])
        expect(pointer.touchEnded(1, time: 0.4), sends: [])
    }

    @Test func theTapRadiusAppliesOnceInTheDirectionOfTravel() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        expect(pointer.touchMoved(1, to: point(94, 108), time: 0.1), sends: [])
        expect(pointer.touchEnded(1, time: 0.2), sends: [Self.middle] + Self.click)

        _ = pointer.touchBegan(2, at: point(100, 100), time: 1)
        expect(pointer.touchMoved(2, to: point(88, 116), time: 1.2), sends: [.move(right: -6, down: 8)])
        // Reversing direction within a stroke doesn't bring the tap guard back.
        expect(pointer.touchMoved(2, to: point(100, 100), time: 1.4), sends: [.move(right: 12, down: -16)])
        expect(pointer.touchEnded(2, time: 1.5), sends: [])
    }

    @Test func aFingerMovesThePointerByAsMuchAsItMoves() {
        var pointer = Self.pointer(.trackpad)
        expect(pointer.touchBegan(1, at: point(700, 50), time: 0), sends: [])
        // Nothing until it has moved for certain.
        expect(pointer.touchMoved(1, to: point(706, 50), time: 0.1), sends: [])
        // The middle comes first, then the part beyond the tap radius.
        expect(pointer.touchMoved(1, to: point(711, 50), time: 0.2), sends: [Self.middle, .move(right: 1, down: 0)])
        expect(pointer.touchMoved(1, to: point(731, 50), time: 0.7), sends: [.move(right: 20, down: 0)])
        expect(pointer.touchMoved(1, to: point(731, 10), time: 1.2), sends: [.move(right: 0, down: -40)])
        // A finger that is told of again where it is sends nothing.
        expect(pointer.touchMoved(1, to: point(731, 10), time: 1.25), sends: [])
        expect(pointer.touchEnded(1, time: 1.3), sends: [])
        #expect(pointer.placement == .trackpad)
        #expect(pointer.held == nil)

        // The next stroke goes on from wherever the Mac's pointer is.
        _ = pointer.touchBegan(2, at: point(100, 300), time: 5)
        expect(pointer.touchMoved(2, to: point(100, 320), time: 5.5), sends: [.move(right: 0, down: 10)])
        expect(pointer.touchMoved(2, to: point(60, 325), time: 6), sends: [.move(right: -40, down: 5)])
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
        // The first 10 points are for taps. All 20 count towards speed.
        expect(pointer.touchMoved(1, to: point(120, 200), time: 0.01),
               sends: [Self.middle, .move(right: 30, down: 0)])
        // 30 points in a fiftieth of a second is 1500 a second.
        expect(pointer.touchMoved(1, to: point(150, 200), time: 0.03), sends: [.move(right: 90, down: 0)])
        // Two touches told of at the same moment move it as a slow one.
        expect(pointer.touchMoved(1, to: point(158, 204), time: 0.03), sends: [.move(right: 8, down: 4)])
    }

    /// One number sets how far the Mac's pointer goes for a finger's
    /// travel, to tune on a phone.
    @Test func theTravelSetsHowFarThePointerGoes() {
        var pointer = DesktopPointer(mode: .trackpad, viewport: DesktopViewport(picture: Self.picture, in: Self.space),
                                     limits: DesktopPointer.Limits(travel: 2.5))
        _ = pointer.touchBegan(1, at: point(100, 200), time: 0)
        expect(pointer.touchMoved(1, to: point(120, 200), time: 1), sends: [Self.middle, .move(right: 25, down: 0)])
        expect(pointer.touchMoved(1, to: point(140, 190), time: 2), sends: [.move(right: 50, down: -25)])
        // And a quick stroke across an iPhone crosses a desktop 1920
        // points wide as it comes.
        var usual = Self.pointer(.trackpad)
        _ = usual.touchBegan(1, at: point(20, 200), time: 0)
        _ = usual.touchMoved(1, to: point(40, 200), time: 0.01)
        var travelled = 0.0
        for step in 1...40 {
            // 20 points every hundredth of a second, for 800 points.
            for input in usual.touchMoved(1, to: point(40 + CGFloat(step) * 20, 200), time: 0.01 + Double(step) * 0.01) {
                if case .move(let right, _) = input { travelled += right }
            }
        }
        #expect(travelled >= 1920)
    }

    /// The Mac stops its pointer at the edge of its display, and still
    /// takes a click there. The phone doesn't know where that edge is, so
    /// it sends every move and never a place of its own.
    @Test func aSwipePastTheEdgeAndThenATapStillClicks() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        expect(pointer.touchMoved(1, to: point(120, 100), time: 1), sends: [Self.middle, .move(right: 10, down: 0)])
        expect(pointer.touchMoved(1, to: point(5120, 100), time: 61), sends: [.move(right: 5000, down: 0)])
        expect(pointer.touchMoved(1, to: point(9120, 4100), time: 201), sends: [.move(right: 4000, down: 4000)])
        expect(pointer.touchEnded(1, time: 202), sends: [])

        _ = pointer.touchBegan(2, at: point(790, 390), time: 203)
        expect(pointer.touchEnded(2, time: 203.1), sends: Self.click)
        _ = pointer.touchBegan(3, at: point(700, 300), time: 210)
        _ = pointer.touchBegan(4, at: point(780, 300), time: 210)
        expect(pointer.touchEnded(3, time: 210.1), sends: Self.rightClick)
        expect(pointer.touchEnded(4, time: 210.1), sends: [])
        #expect(pointer.placement == .trackpad)
    }

    @Test func aTapClicksWhereThePointerIs() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(20, 380), time: 0)
        // A finger rolls a little as it taps.
        expect(pointer.touchMoved(1, to: point(26, 384), time: 0.05), sends: [])
        // The first thing sent is the middle, or the Mac would take no
        // click.
        expect(pointer.touchEnded(1, time: 0.1), sends: [Self.middle] + Self.click)
        #expect(pointer.held == nil)
        // After that a tap is only a click, wherever the finger is.
        _ = pointer.touchBegan(2, at: point(600, 100), time: 5)
        expect(pointer.touchEnded(2, time: 5.1), sends: Self.click)
    }

    @Test func aFingerThatRestsAndLiftsDoesNothing() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(20, 380), time: 0)
        #expect(pointer.deadline == nil)
        expect(pointer.touchEnded(1, time: 0.5), sends: [])
        #expect(pointer.placement == .unknown)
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
        // Once they have moved for certain the Mac scrolls by how far they
        // go from there. The middle comes first, as nothing was sent yet.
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

        // The next scroll sends no place of its own.
        _ = pointer.touchBegan(3, at: point(300, 100), time: 2)
        _ = pointer.touchBegan(4, at: point(380, 100), time: 2)
        expect(pointer.touchesMoved([3: point(300, 120), 4: point(380, 120)], time: 2.1), sends: [])
        expect(pointer.touchesMoved([3: point(300, 150), 4: point(380, 150)], time: 2.2),
               sends: [.scroll(right: 0, down: 30)])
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
        expect(pointer.timePassed(0.4), sends: [.button(.primary, pressed: true)])
        #expect(pointer.held == .primary)
        #expect(pointer.deadline == nil)
        expect(pointer.timePassed(5), sends: [])
        // Then move.
        expect(pointer.touchMoved(2, to: point(120, 98), time: 6), sends: [])
        expect(pointer.touchMoved(2, to: point(160, 138), time: 7), sends: [.move(right: 40, down: 40)])
        expect(pointer.touchEnded(2, time: 8), sends: [.button(.primary, pressed: false)])
        #expect(pointer.held == nil)
        // A tap after a drag is one click, not the second of two.
        _ = pointer.touchBegan(3, at: point(100, 100), time: 8.1)
        #expect(pointer.deadline == nil)
        expect(pointer.touchEnded(3, time: 8.2), sends: Self.click)
    }

    @Test func aDoubleTapThatMovesAtOnceDragsFromThere() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        _ = pointer.touchEnded(1, time: 0.1)
        _ = pointer.touchBegan(2, at: point(100, 100), time: 0.2)
        // It moves before the button would have gone down.
        expect(pointer.touchMoved(2, to: point(100, 115), time: 0.25), sends: [.button(.primary, pressed: true)])
        expect(pointer.touchMoved(2, to: point(100, 135), time: 1.25), sends: [.move(right: 0, down: 20)])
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
        expect(sent, sends: [Self.middle] + Self.click + Self.click + Self.click)
        #expect(pointer.held == nil)
        // A second tap that stays a while still clicks once, and lets go.
        _ = pointer.touchBegan(7, at: point(100, 100), time: 0.6)
        expect(pointer.touchEnded(7, time: 0.9), sends: Self.click)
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
        expect(pointer.touchEnded(2, time: 0.33), sends: Self.rightClick)
        expect(pointer.touchEnded(3, time: 0.35), sends: [])
    }

    /// A pinched view would have to follow the pointer, and an older Mac or
    /// a computer that runs Sunshine doesn't say where that is.
    @Test func aPinchDoesNothingUntilTheMacSaysWhereItsPointerIs() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(300, 200), time: 0)
        _ = pointer.touchBegan(2, at: point(400, 200), time: 0)
        expect(pointer.touchesMoved([1: point(280, 200), 2: point(420, 200)], time: 0.1), sends: [])
        expect(pointer.touchesMoved([1: point(100, 200), 2: point(600, 200)], time: 0.2), sends: [])
        // Nor does it scroll or right-click once it is a pinch.
        expect(pointer.touchesMoved([1: point(100, 300), 2: point(600, 300)], time: 0.3), sends: [])
        expect(pointer.touchEnded(1, time: 0.35), sends: [])
        expect(pointer.touchEnded(2, time: 0.35), sends: [])
        #expect(pointer.viewport.showsAll)
        #expect(pointer.placement == .unknown)
    }

    /// Nothing on the Mac moves until someone touches the screen.
    @Test(arguments: PointerMode.allCases)
    func nothingIsSentUntilAFingerDoesSomething(_ mode: PointerMode) {
        var pointer = Self.pointer(mode)
        pointer.resize(to: CGSize(width: 400, height: 800))
        expect(pointer.timePassed(100), sends: [])
        expect(pointer.letGo(), sends: [])
        expect(pointer.touchesCancelled(), sends: [])
        expect(pointer.switchMode(to: mode == .trackpad ? .touch : .trackpad), sends: [])
        expect(pointer.switchMode(to: mode), sends: [])
        #expect(pointer.placement == .unknown)
        #expect(pointer.held == nil)
    }

    /// A finger in Touch mode may have put the pointer on the black beside
    /// the Mac's display in its picture, where the Mac takes no click.
    @Test func trackpadModeStartsFromTheMiddleAgainOnceTouchModeHasPutThePointerSomewhere() {
        var pointer = Self.pointer(.trackpad)
        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        expect(pointer.touchEnded(1, time: 0.1), sends: [Self.middle] + Self.click)

        // Touch mode and back, with no touch between: nothing has moved it.
        expect(pointer.switchMode(to: .touch), sends: [])
        expect(pointer.switchMode(to: .trackpad), sends: [])
        _ = pointer.touchBegan(2, at: point(100, 100), time: 1)
        expect(pointer.touchEnded(2, time: 1.1), sends: Self.click)

        _ = pointer.switchMode(to: .touch)
        _ = pointer.touchBegan(3, at: point(200, 300), time: 2)
        expect(pointer.touchEnded(3, time: 2.1), sends: [.place(x: 0.25, y: 0.75)] + Self.click)
        #expect(pointer.placement == .placed(PicturePlace(x: 0.25, y: 0.75)))
        // Changing mode moves nothing by itself.
        expect(pointer.switchMode(to: .trackpad), sends: [])
        _ = pointer.touchBegan(4, at: point(100, 100), time: 3)
        expect(pointer.touchMoved(4, to: point(120, 100), time: 4), sends: [Self.middle, .move(right: 10, down: 0)])
        expect(pointer.touchMoved(4, to: point(150, 100), time: 5), sends: [.move(right: 30, down: 0)])
        #expect(pointer.placement == .trackpad)
    }

    /// Nobody may be left with a view they can't pinch back: a pinch does
    /// nothing in Trackpad mode for a Mac that doesn't say where its pointer
    /// is.
    @Test func switchingToTrackpadModeShowsTheWholeDesktopAgain() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(300, 200), time: 0)
        _ = pointer.touchBegan(2, at: point(400, 200), time: 0)
        _ = pointer.touchMoved(2, to: point(420, 200), time: 0.1)
        _ = pointer.touchMoved(2, to: point(660, 200), time: 0.2)
        #expect(!pointer.viewport.showsAll)
        // Fingers still down: they do nothing more, and least of all pinch.
        expect(pointer.switchMode(to: .trackpad), sends: [])
        #expect(pointer.viewport == DesktopViewport(picture: Self.picture, in: Self.space))
        expect(pointer.touchMoved(2, to: point(760, 200), time: 0.3), sends: [])
        _ = pointer.touchEnded(1, time: 0.4)
        _ = pointer.touchEnded(2, time: 0.4)
        #expect(pointer.viewport.showsAll)
        // Going back to Touch mode shows the whole desktop too.
        expect(pointer.switchMode(to: .touch), sends: [])
        #expect(pointer.viewport.showsAll)
        #expect(pointer.placement == .unknown)
    }

    /// The device turns, a window is resized or the keyboard comes up: a
    /// pinched view keeps what was in its middle, as far as the picture's
    /// edges allow.
    @Test func aPinchedViewSettlesWhenTheSpaceChanges() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(300, 200), time: 0)
        _ = pointer.touchBegan(2, at: point(400, 200), time: 0)
        _ = pointer.touchMoved(2, to: point(420, 200), time: 0.1)
        _ = pointer.touchMoved(2, to: point(660, 200), time: 0.2)
        expectNear(pointer.viewport.zoom, 3)
        var settled = pointer.viewport
        settled.resize(to: CGSize(width: 800, height: 150))
        pointer.resize(to: CGSize(width: 800, height: 150))
        #expect(pointer.viewport == settled)
    }

    // MARK: Following the pointer

    /// Two fingers on the middle of an 800 by 400 space, or another, part
    /// until the picture is `scale` times larger.
    private func pinch(_ pointer: inout DesktopPointer, by scale: CGFloat) {
        let middle = CGPoint(x: pointer.viewport.space.width / 2, y: pointer.viewport.space.height / 2)
        // Far enough apart that they pinch before they are counted from.
        func apart(_ distance: CGFloat) -> [Int: CGPoint] {
            [101: point(middle.x - distance / 2, middle.y), 102: point(middle.x + distance / 2, middle.y)]
        }
        let start: CGFloat = 200, counted = start + (scale > 1 ? 20 : -20)
        for (id, point) in apart(start) { expect(pointer.touchBegan(id, at: point, time: 50), sends: []) }
        expect(pointer.touchesMoved(apart(counted), time: 50.1), sends: [])
        expect(pointer.touchesMoved(apart(counted * scale), time: 50.2), sends: [])
        for id in [101, 102] { expect(pointer.touchEnded(id, time: 50.3), sends: []) }
    }

    private static func shown(_ x: Double, _ y: Double) -> ReportedPointer { .shown(PicturePlace(x: x, y: y)) }

    @Test func aPinchZoomsAboutThePointerOnceTheMacSaysWhereItIs() {
        var pointer = Self.pointer(.trackpad)
        pointer.pointerReported(Self.shown(0.25, 0.75))
        #expect(pointer.viewport.showsAll)
        // The fingers are on the middle, which means nothing in this mode:
        // the pointer stays where it is on the screen.
        pinch(&pointer, by: 2)
        expectNear(pointer.viewport.zoom, 2)
        expect(pointer.viewport.point(of: PicturePlace(x: 0.25, y: 0.75)), is: point(200, 300))
        pinch(&pointer, by: 10)
        expectNear(pointer.viewport.zoom, 4)
        expect(pointer.viewport.point(of: PicturePlace(x: 0.25, y: 0.75)), is: point(200, 300))
        // Pinched back, the whole desktop shows. The Mac was told nothing.
        pinch(&pointer, by: 0.1)
        #expect(pointer.viewport.showsAll)
        #expect(pointer.placement == .unknown)
    }

    /// Two fingers that move as they part would drag the view away from the
    /// pointer.
    @Test func aPinchThatDriftsDoesNotMoveTheView() {
        var pointer = Self.pointer(.trackpad)
        pointer.pointerReported(Self.shown(0.5, 0.5))
        _ = pointer.touchBegan(1, at: point(300, 100), time: 0)
        _ = pointer.touchBegan(2, at: point(400, 100), time: 0)
        _ = pointer.touchesMoved([1: point(290, 100), 2: point(410, 100)], time: 0.1)
        _ = pointer.touchesMoved([1: point(390, 300), 2: point(630, 300)], time: 0.2)
        expectNear(pointer.viewport.zoom, 2)
        expect(pointer.viewport.point(of: PicturePlace(x: 0.5, y: 0.5)), is: point(400, 200))
    }

    @Test func aPinchZoomsAboutTheMiddleWhileThePointerIsOnAnotherDisplay() {
        var pointer = Self.pointer(.trackpad)
        pointer.pointerReported(.elsewhere)
        pinch(&pointer, by: 2)
        expect(pointer.viewport.frame, is: CGRect(x: -400, y: -200, width: 1600, height: 800))
        // It comes back by the edge between the two displays, and the view
        // goes there.
        pointer.pointerReported(Self.shown(1, 0.5))
        expect(pointer.viewport.frame, is: CGRect(x: -800, y: -200, width: 1600, height: 800))
        // It leaves again: the view stays.
        pointer.pointerReported(.elsewhere)
        expect(pointer.viewport.frame, is: CGRect(x: -800, y: -200, width: 1600, height: 800))
    }

    /// iPhone in landscape, iPad both ways, and an iPad window that is
    /// narrow or short.
    private static let spaces = [CGSize(width: 874, height: 402), CGSize(width: 1210, height: 834),
                                 CGSize(width: 834, height: 1210), CGSize(width: 320, height: 834),
                                 CGSize(width: 1210, height: 300)]

    /// The pointer goes all over the desktop, corners included. It is never
    /// out of sight, nor near an edge with more of the desktop beyond it.
    /// The view moves only when it has to.
    @Test(arguments: spaces, [1, 1.3, 2, 3, 4] as [CGFloat])
    func theViewFollowsThePointerAtEachZoom(_ space: CGSize, _ zoom: CGFloat) throws {
        var pointer = Self.pointer(.trackpad, in: space)
        pointer.pointerReported(Self.shown(0.5, 0.5))
        if zoom > 1 { pinch(&pointer, by: zoom) }
        expectNear(pointer.viewport.zoom, zoom)
        let path = [(0.5, 0.5), (0.52, 0.5), (0.7, 0.6), (1, 1), (0.99, 0.2), (1, 0), (0.4, 0.05), (0, 0), (0, 0.6),
                    (0, 1), (0.5, 0.9), (0.31, 0.44)]
        for (x, y) in path {
            let place = PicturePlace(x: x, y: y)
            let before = try #require(pointer.viewport.frame)
            let was = try #require(pointer.viewport.point(of: place))
            pointer.pointerReported(.shown(place))
            let frame = try #require(pointer.viewport.frame)
            let now = try #require(pointer.viewport.point(of: place))
            #expect(frame.size == before.size)
            Self.expectSettled(now.x, was.x, from: before.minX, to: frame.minX, length: frame.width,
                               space: space.width, "across to \(place)")
            Self.expectSettled(now.y, was.y, from: before.minY, to: frame.minY, length: frame.height,
                               space: space.height, "down to \(place)")
        }
        if zoom == 1 { #expect(pointer.viewport.showsAll) }
    }

    /// One side of the view after the pointer came to `now`, which was at
    /// `was` before the picture's edge moved `from` one point `to` another.
    private static func expectSettled(_ now: CGFloat, _ was: CGFloat, from: CGFloat, to: CGFloat, length: CGFloat,
                                      space: CGFloat, _ comment: Comment) {
        let margin: CGFloat = 64, near: CGFloat = 0.001
        guard length > space else {
            // All of this side shows, so it never moves.
            #expect(abs(to - from) < near, comment)
            return
        }
        #expect(now > -near && now < space + near, comment)
        // Near an edge only where the desktop ends there.
        #expect(now > margin - near || abs(to) < near, comment)
        #expect(now < space - margin + near || abs(to + length - space) < near, comment)
        // No gap opens beside the picture.
        #expect(to < near && to + length > space - near, comment)
        // It moves only for a pointer that was too near an edge, and then
        // no further than to the margin.
        if was >= margin, was <= space - margin {
            #expect(abs(to - from) < near, comment)
        } else if was < margin {
            #expect(to > from - near && now < margin + near, comment)
        } else {
            #expect(to < from + near && now > space - margin - near, comment)
        }
    }

    @Test func theViewDoesNotFollowThePointerInTouchMode() {
        var pointer = Self.pointer(.touch)
        pointer.pointerReported(Self.shown(0.5, 0.5))
        pinch(&pointer, by: 2)
        let frame = pointer.viewport.frame
        pointer.pointerReported(Self.shown(0, 0))
        #expect(pointer.viewport.frame == frame)
        // Trackpad mode keeps the zoom, and brings the pointer into sight.
        expect(pointer.switchMode(to: .trackpad), sends: [])
        expect(pointer.viewport.frame, is: CGRect(x: 0, y: 0, width: 1600, height: 800))
        // Touch mode takes the view as it is.
        expect(pointer.switchMode(to: .touch), sends: [])
        expect(pointer.viewport.frame, is: CGRect(x: 0, y: 0, width: 1600, height: 800))
    }

    /// The keyboard comes up, or the device turns.
    @Test func thePointerStaysInSightWhenTheSpaceChanges() throws {
        var pointer = Self.pointer(.trackpad)
        pointer.pointerReported(Self.shown(0.5, 0.5))
        pinch(&pointer, by: 4)
        // 64 points from the bottom.
        pointer.pointerReported(Self.shown(0.5, 0.585))
        expectNear(try #require(pointer.viewport.point(of: PicturePlace(x: 0.5, y: 0.585))).y, 336)
        pointer.resize(to: CGSize(width: 800, height: 200))
        expectNear(pointer.viewport.zoom, 4)
        let place = try #require(pointer.viewport.point(of: PicturePlace(x: 0.5, y: 0.585)))
        #expect(place.y >= 64 - 1e-9 && place.y <= 136 + 1e-9)
    }

    /// A mouse has the Mac's pointer under it, so a view that moved for it
    /// would run away from the mouse.
    @Test func theViewStaysForAMouseUntilAFingerMovesThePointer() {
        var pointer = Self.pointer(.trackpad)
        pointer.pointerReported(Self.shown(0.5, 0.5))
        pinch(&pointer, by: 2)
        let frame = pointer.viewport.frame
        // Near the right edge, where the picture goes on.
        expect(pointer.mouseMoved(to: point(790, 200)), sends: [.place(x: 0.74375, y: 0.5)])
        pointer.pointerReported(Self.shown(0.74375, 0.5))
        #expect(pointer.viewport.frame == frame)
        #expect(pointer.arrowHidesIn == CGRect(x: 0, y: 0, width: 800, height: 400))

        _ = pointer.touchBegan(1, at: point(100, 100), time: 0)
        _ = pointer.touchMoved(1, to: point(111, 100), time: 0.1)
        expect(pointer.touchMoved(1, to: point(121, 100), time: 0.3), sends: [.move(right: 10, down: 0)])
        #expect(pointer.viewport.frame == frame)
        pointer.pointerReported(Self.shown(0.75, 0.5))
        expect(pointer.viewport.point(of: PicturePlace(x: 0.75, y: 0.5)), is: point(736, 200))
    }

    // MARK: Touch mode

    @Test func aTapClicksWhereItLands() {
        var pointer = Self.pointer(.touch)
        _ = pointer.touchBegan(1, at: point(200, 300), time: 0)
        expect(pointer.touchMoved(1, to: point(204, 296), time: 0.05), sends: [])
        expect(pointer.touchEnded(1, time: 0.1), sends: [.place(x: 0.25, y: 0.75)] + Self.click)
        #expect(pointer.placement == .placed(PicturePlace(x: 0.25, y: 0.75)))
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
        #expect(beside.placement == .unknown)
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
        #expect(pointer.placement == .unknown)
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
        #expect(pointer.placement == .unknown)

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

    /// A tap of finger 5 in the middle of the picture clicks as a first
    /// tap would: nothing of the touches before is remembered.
    private func expectStartsAfresh(_ pointer: inout DesktopPointer,
                                    sourceLocation: SourceLocation = #_sourceLocation) {
        let first: [PointerInput] = pointer.mode == .trackpad && pointer.placement == .trackpad ? [] : [Self.middle]
        _ = pointer.touchBegan(5, at: point(400, 200), time: 10)
        expect(pointer.touchEnded(5, time: 10.1), sends: first + Self.click, sourceLocation: sourceLocation)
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
            var isPlaced = false
            var time = 0.0
            func check(_ sent: [PointerInput], _ comment: Comment) {
                for input in sent {
                    // The Mac takes nothing until it has been told a place.
                    if case .place = input { isPlaced = true }
                    #expect(isPlaced, comment)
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
