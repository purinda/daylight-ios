import DaylightInput
import Testing
@testable import Daylight

/// What the desktop's pointer sends, as DaylightInput's messages, for a
/// desktop whose picture is 1920 by 1080.
struct PointerMessagesTests {
    private var pointer = PointerMessages(width: 1920, height: 1080)

    // MARK: Moving

    @Test mutating func movesByWholePoints() throws {
        #expect(pointer.messages(for: .move(right: 12, down: -7)) == [try .pointerMovement(dx: 12, dy: -7)])
        #expect(pointer.messages(for: .move(right: 0, down: 3)) == [try .pointerMovement(dx: 0, dy: 3)])
    }

    @Test mutating func keepsPartsOfAPointForTheNextMove() throws {
        #expect(pointer.messages(for: .move(right: 0.4, down: -0.4)).isEmpty)
        #expect(pointer.messages(for: .move(right: 0.4, down: -0.4)).isEmpty)
        // 1.2 right and 1.2 up have built up.
        #expect(pointer.messages(for: .move(right: 0.4, down: -0.4)) == [try .pointerMovement(dx: 1, dy: -1)])
        // 0.2 of each is left, so 0.8 more is another point.
        #expect(pointer.messages(for: .move(right: 0.8, down: -0.8)) == [try .pointerMovement(dx: 1, dy: -1)])
        #expect(pointer.messages(for: .move(right: 2.5, down: 0)) == [try .pointerMovement(dx: 2, dy: 0)])
        #expect(pointer.messages(for: .move(right: -0.5, down: 0)).isEmpty)
        #expect(pointer.messages(for: .move(right: -1, down: 0)) == [try .pointerMovement(dx: -1, dy: 0)])
    }

    @Test mutating func aMoveOfNothingSendsNothing() {
        #expect(pointer.messages(for: .move(right: 0, down: 0)).isEmpty)
    }

    @Test mutating func aMoveTooFarForOneMessageGoesAsFarAsOneHolds() throws {
        #expect(pointer.messages(for: .move(right: 100_000, down: -100_000))
            == [try .pointerMovement(dx: .max, dy: .min)])
        // What didn't fit is dropped, not sent later.
        #expect(pointer.messages(for: .move(right: 1, down: 1)) == [try .pointerMovement(dx: 1, dy: 1)])
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity])
    mutating func aNumberThatIsntOneSendsNothing(_ number: Double) throws {
        #expect(pointer.messages(for: .move(right: number, down: 1)).isEmpty)
        #expect(pointer.messages(for: .place(x: 0.5, y: number)).isEmpty)
        #expect(pointer.messages(for: .scroll(right: number, down: 0)).isEmpty)
        #expect(pointer.messages(for: .scrollNotches(right: 0, down: number)).isEmpty)
        // Nothing of it is kept.
        #expect(pointer.messages(for: .move(right: 1, down: 1)) == [try .pointerMovement(dx: 1, dy: 1)])
    }

    // MARK: Going to a place

    @Test(arguments: [(0.0, 0.0, 0, 0), (1.0, 1.0, 1919, 1079), (0.5, 0.5, 960, 540), (0.25, 0.75, 480, 809),
                      // Outside the picture is its nearest edge.
                      (-0.2, 1.4, 0, 1079), (3.0, -1.0, 1919, 0)])
    mutating func goesToAPlaceInThePicture(_ x: Double, _ y: Double, _ column: Int, _ row: Int) throws {
        #expect(pointer.messages(for: .place(x: x, y: y))
            == [try .pointerPosition(x: column, y: row, width: 1920, height: 1080)])
    }

    @Test func aPictureWithNoSizeHasNoPlaces() {
        var pointer = PointerMessages(width: 0, height: 0)
        #expect(pointer.messages(for: .place(x: 0.5, y: 0.5)).isEmpty)
    }

    // MARK: Buttons

    @Test(arguments: [(PointerButton.primary, MouseButton.left), (.secondary, .right), (.middle, .middle),
                      (.back, .back), (.forward, .forward)])
    mutating func pressesAndLetsGoOfEachButton(_ button: PointerButton, _ mouse: MouseButton) {
        #expect(pointer.messages(for: .button(button, pressed: true)) == [.button(mouse, pressed: true)])
        #expect(pointer.messages(for: .button(button, pressed: false)) == [.button(mouse, pressed: false)])
    }

    // MARK: Scrolling

    /// The Mac scrolls up for a positive amount, which moves what is under
    /// the pointer down, and to the right for one, which moves it left.
    @Test mutating func scrollsWhatIsUnderThePointerTheWayItIsDragged() {
        var mac = Scrolling()
        #expect(pointer.messages(for: .scroll(right: 0, down: 10)) == mac.scroll(points: 10, along: .vertical))
        #expect(pointer.messages(for: .scroll(right: 0, down: -10)) == mac.scroll(points: -10, along: .vertical))
        #expect(pointer.messages(for: .scroll(right: 10, down: 0)) == mac.scroll(points: -10, along: .horizontal))
        #expect(pointer.messages(for: .scroll(right: -10, down: 0)) == mac.scroll(points: 10, along: .horizontal))
    }

    @Test mutating func scrollsBothWaysAtOnceSidewaysFirst() {
        var mac = Scrolling()
        let sideways = mac.scroll(points: -4, along: .horizontal), upright = mac.scroll(points: 6, along: .vertical)
        #expect(sideways.count == 1 && upright.count == 1)
        #expect(pointer.messages(for: .scroll(right: 4, down: 6)) == sideways + upright)
    }

    @Test mutating func keepsPartsOfAPointForTheNextScroll() {
        var mac = Scrolling()
        #expect(pointer.messages(for: .scroll(right: 0, down: 0.6)).isEmpty)
        #expect(pointer.messages(for: .scroll(right: 0, down: 0.6)) == mac.scroll(points: 1.2, along: .vertical))
        #expect(pointer.messages(for: .scroll(right: 0, down: 0)).isEmpty)
    }

    @Test mutating func scrollsByNotchesOfAWheel() {
        var mac = Scrolling()
        #expect(pointer.messages(for: .scrollNotches(right: 0, down: 2)) == mac.scroll(notches: 2, along: .vertical))
        #expect(pointer.messages(for: .scrollNotches(right: 1, down: 0)) == mac.scroll(notches: -1, along: .horizontal))
        #expect(pointer.messages(for: .scrollNotches(right: 0, down: 0.5)).isEmpty)
        #expect(pointer.messages(for: .scrollNotches(right: 0, down: 0.5)).count == 1)
    }

    /// Notches and points build up apart, as the Mac scrolls them apart.
    @Test mutating func aPartOfANotchIsntAPartOfAPoint() {
        #expect(pointer.messages(for: .scrollNotches(right: 0, down: 0.5)).isEmpty)
        #expect(pointer.messages(for: .scroll(right: 0, down: 0.5)).isEmpty)
        #expect(pointer.messages(for: .scroll(right: 0, down: 0.5)).count == 1)
    }
}
