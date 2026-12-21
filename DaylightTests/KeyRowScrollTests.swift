import CoreGraphics
import Testing
@testable import Daylight

/// Where the key row goes as its width changes: to its end as it first
/// gets a width with fn on, and where it was at its end; otherwise it keeps
/// its place, with the same key at its start. How the row carries this out
/// as a window is resized is left to an XCUITest.
struct KeyRowScrollTests {
    /// A row 742 points wide that shows F1 to F12 and fn, at its end.
    private let atEnd = KeyRowScroll(offset: 270, visibleWidth: 742, contentWidth: 1012)

    @Test func goesToItsEndAsItFirstGetsAWidthWithFnOn() {
        #expect(KeyRowScroll.goesToEnd(afterWidthChangeFrom: nil, showsFunctionKeys: true))
        #expect(!KeyRowScroll.goesToEnd(afterWidthChangeFrom: nil, showsFunctionKeys: false))
        // Laid out at no width first, as the keyboard's accessory is.
        let unlaid = KeyRowScroll(offset: 0, visibleWidth: 0, contentWidth: 966)
        #expect(KeyRowScroll.goesToEnd(afterWidthChangeFrom: unlaid, showsFunctionKeys: true))
        #expect(!KeyRowScroll.goesToEnd(afterWidthChangeFrom: unlaid, showsFunctionKeys: false))
    }

    @Test func staysAtItsEndAsItsWidthChanges() {
        #expect(atEnd.isAtEnd)
        #expect(KeyRowScroll.goesToEnd(afterWidthChangeFrom: atEnd, showsFunctionKeys: true))
        #expect(KeyRowScroll.goesToEnd(afterWidthChangeFrom: atEnd, showsFunctionKeys: false))
    }

    @Test func keepsItsPlaceElsewhereAsItsWidthChanges() {
        for offset in [0, 108, 216] as [CGFloat] {
            let scrolled = KeyRowScroll(offset: offset, visibleWidth: 742, contentWidth: 1012)
            #expect(!scrolled.isAtEnd)
            #expect(!KeyRowScroll.goesToEnd(afterWidthChangeFrom: scrolled, showsFunctionKeys: true))
        }
    }

    @Test func keepsItsPlaceWhereEveryKeyFits() {
        // esc to ⌘, the arrows and fn, in a row wider than they are.
        let fits = KeyRowScroll(offset: 0, visibleWidth: 742, contentWidth: 534)
        #expect(!fits.isAtEnd)
        #expect(!KeyRowScroll.goesToEnd(afterWidthChangeFrom: fits, showsFunctionKeys: false))
    }

    @Test func countsTheEndToWithinHalfAPoint() {
        #expect(KeyRowScroll(offset: 269.6, visibleWidth: 742, contentWidth: 1012).isAtEnd)
        #expect(!KeyRowScroll(offset: 269, visibleWidth: 742, contentWidth: 1012).isAtEnd)
    }
}
