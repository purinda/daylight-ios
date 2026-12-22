import CoreGraphics
import Testing
@testable import Daylight

/// Where the key row keeps its place as its width changes: at its end, or
/// with the same key at its start. How the row follows its place as a
/// window is resized, and as a finger scrolls the keys, is left to an
/// XCUITest.
struct KeyRowPlaceTests {
    /// A row 742 points wide that shows F1 to F12 and fn, with the room
    /// after fn, scrolled `offset` points.
    private func row(at offset: CGFloat, visibleWidth: CGFloat = 742, contentWidth: CGFloat = 1066) -> KeyRowScroll {
        KeyRowScroll(offset: offset, visibleWidth: visibleWidth, contentWidth: contentWidth)
    }

    @Test func goesToItsEndAsItGetsItsWidthWithFnOn() {
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: true)
        #expect(place.keepsToEnd)
        place.widthChanges(from: 0, showsFunctionKeys: false)
        #expect(!place.keepsToEnd)
    }

    @Test func keepsItsPlaceAsItsWidthChanges() {
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: true)
        place.keysLaidOut(row(at: 324), forWidth: 742)
        place.widthChanges(from: 742, showsFunctionKeys: true)
        #expect(place.keepsToEnd)
        place.keysStartMoving(at: row(at: 324))
        place.keysComeToRest(at: row(at: 108))
        place.widthChanges(from: 742, showsFunctionKeys: true)
        #expect(!place.keepsToEnd)
    }

    /// Where every key fits, the row shows its start and its end at once.
    /// As it narrows, it shows what opening at the new width shows: its end,
    /// with fn in view, with fn on, and its start with fn off, however it
    /// was scrolled before.
    @Test(arguments: [true, false])
    func keepsItsPlaceWhereEveryKeyFits(showsFunctionKeys fnOn: Bool) {
        // esc to ⌘, F1 to F12 or the arrows, and fn. A width where they
        // don't all fit, their own width there, with the arrows' narrow
        // keys, and the room after fn.
        let narrow: CGFloat = fnOn ? 742 : 342
        let keys: CGFloat = fnOn ? 1020 : 524
        let room: CGFloat = fnOn ? 46 : 10
        // A width where they do fit, and their own width there.
        let wide: CGFloat = fnOn ? 1022 : 742
        let wideKeys: CGFloat = fnOn ? 1020 : 588
        let end = keys + room - narrow
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: fnOn)
        place.keysLaidOut(row(at: fnOn ? end : 0, visibleWidth: narrow, contentWidth: keys + room), forWidth: narrow)
        // Scrolled away from where the row opened.
        place.keysStartMoving(at: row(at: fnOn ? end : 0, visibleWidth: narrow, contentWidth: keys + room))
        place.keysComeToRest(at: row(at: fnOn ? 0 : end, visibleWidth: narrow, contentWidth: keys + room))
        #expect(place.keepsToEnd != fnOn)
        // Widened until every key fits, then narrowed again.
        place.widthChanges(from: narrow, showsFunctionKeys: fnOn)
        #expect(place.keepsToEnd != fnOn)
        place.keysLaidOut(row(at: 0, visibleWidth: wide, contentWidth: wideKeys), forWidth: wide)
        place.widthChanges(from: wide, showsFunctionKeys: fnOn)
        #expect(place.keepsToEnd == fnOn)
    }

    @Test func notesWhetherEveryKeyFitsOnlyOnceTheKeysAreLaidOutForTheWidth() {
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: true)
        place.keysLaidOut(row(at: 324), forWidth: 742)
        place.keysStartMoving(at: row(at: 324))
        place.keysComeToRest(at: row(at: 108))
        place.widthChanges(from: 742, showsFunctionKeys: true)
        place.keysLaidOut(row(at: 0, visibleWidth: 1022, contentWidth: 1066), forWidth: 742)
        place.keysLaidOut(row(at: 0, visibleWidth: 1022, contentWidth: 1020), forWidth: 1022)
        // Narrowed: the first reading still has the keys laid out for 1022.
        place.keysLaidOut(row(at: 0, visibleWidth: 742, contentWidth: 1020), forWidth: 1022)
        place.widthChanges(from: 1022, showsFunctionKeys: true)
        #expect(place.keepsToEnd)
    }

    @Test func goesToItsEndAsFnTurnsOn() {
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: false)
        place.turnFunctionKeysOn()
        #expect(place.keepsToEnd)
    }

    @Test func keepsToWhereTheKeysComeToRest() {
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: true)
        place.keysStartMoving(at: row(at: 324))
        place.keysComeToRest(at: row(at: 108))
        #expect(!place.keepsToEnd)
        place.keysStartMoving(at: row(at: 108))
        place.keysComeToRest(at: row(at: 324))
        #expect(place.keepsToEnd)
        place.keysStartMoving(at: row(at: 324))
        place.keysComeToRest(at: row(at: 0))
        #expect(!place.keepsToEnd)
    }

    @Test func keysTouchedWithoutMovingChangeNothing() {
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: true)
        place.keysStartMoving(at: row(at: 324))
        place.keysComeToRest(at: row(at: 324))
        #expect(place.keepsToEnd)
        // Where every key fits, the keys can't move.
        place.widthChanges(from: 0, showsFunctionKeys: false)
        place.keysStartMoving(at: row(at: 0, contentWidth: 588))
        place.keysComeToRest(at: row(at: 0, contentWidth: 588))
        #expect(!place.keepsToEnd)
    }

    @Test func comingToRestWithoutMovingChangesNothing() {
        var place = KeyRowPlace()
        place.widthChanges(from: 0, showsFunctionKeys: true)
        place.keysComeToRest(at: row(at: 108))
        #expect(place.keepsToEnd)
        place.keysStartMoving(at: row(at: 324))
        place.keysComeToRest(at: row(at: 108))
        place.keysComeToRest(at: row(at: 324))
        #expect(!place.keepsToEnd)
    }

    @Test func isAtItsEndToWithinHalfAPoint() {
        #expect(row(at: 324).isAtEnd)
        #expect(row(at: 323.6).isAtEnd)
        #expect(!row(at: 323).isAtEnd)
        #expect(row(at: 0, contentWidth: 588).isAtEnd)
    }
}
