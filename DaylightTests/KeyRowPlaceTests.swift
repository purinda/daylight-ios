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
    private func row(at offset: CGFloat, visibleWidth: CGFloat = 742, contentWidth: CGFloat = 1012) -> KeyRowScroll {
        KeyRowScroll(offset: offset, visibleWidth: visibleWidth, contentWidth: contentWidth)
    }

    @Test func goesToItsEndAsItGetsItsWidthWithFnOn() {
        var place = KeyRowPlace()
        place.rowGetsItsWidth(showsFunctionKeys: true)
        #expect(place.keepsToEnd)
        place.rowGetsItsWidth(showsFunctionKeys: false)
        #expect(!place.keepsToEnd)
    }

    @Test func goesToItsEndAsFnTurnsOn() {
        var place = KeyRowPlace()
        place.rowGetsItsWidth(showsFunctionKeys: false)
        place.turnFunctionKeysOn()
        #expect(place.keepsToEnd)
    }

    @Test func keepsToWhereTheKeysComeToRest() {
        var place = KeyRowPlace()
        place.rowGetsItsWidth(showsFunctionKeys: true)
        place.keysStartMoving(at: row(at: 270))
        place.keysComeToRest(at: row(at: 108))
        #expect(!place.keepsToEnd)
        place.keysStartMoving(at: row(at: 108))
        place.keysComeToRest(at: row(at: 270))
        #expect(place.keepsToEnd)
        place.keysStartMoving(at: row(at: 270))
        place.keysComeToRest(at: row(at: 0))
        #expect(!place.keepsToEnd)
    }

    @Test func keysTouchedWithoutMovingChangeNothing() {
        var place = KeyRowPlace()
        place.rowGetsItsWidth(showsFunctionKeys: true)
        place.keysStartMoving(at: row(at: 270))
        place.keysComeToRest(at: row(at: 270))
        #expect(place.keepsToEnd)
        // Where every key fits, the keys can't move.
        place.rowGetsItsWidth(showsFunctionKeys: false)
        place.keysStartMoving(at: row(at: 0, contentWidth: 534))
        place.keysComeToRest(at: row(at: 0, contentWidth: 534))
        #expect(!place.keepsToEnd)
    }

    @Test func comingToRestWithoutMovingChangesNothing() {
        var place = KeyRowPlace()
        place.rowGetsItsWidth(showsFunctionKeys: true)
        place.keysComeToRest(at: row(at: 108))
        #expect(place.keepsToEnd)
        place.keysStartMoving(at: row(at: 270))
        place.keysComeToRest(at: row(at: 108))
        place.keysComeToRest(at: row(at: 270))
        #expect(!place.keepsToEnd)
    }

    /// Before iOS 18: a row at its end as the window narrows by 10 points,
    /// with the readings SwiftUI gives: the row's new width, the keys' new
    /// room, then the keys as SwiftUI moves and settles them.
    @Test func keepsToItsEndAsSwiftUISettlesTheKeysBeforeIOS18() {
        var place = KeyRowPlace()
        place.note(row(at: 0, contentWidth: 966))
        place.note(row(at: 0))
        place.rowGetsItsWidth(showsFunctionKeys: true)
        place.note(row(at: 270))
        place.note(row(at: 270, visibleWidth: 732))
        place.note(row(at: 270, visibleWidth: 732, contentWidth: 1002))
        place.note(row(at: 260, visibleWidth: 732, contentWidth: 1002))
        #expect(place.keepsToEnd)
        place.note(row(at: 270, visibleWidth: 732, contentWidth: 1002))
        #expect(place.keepsToEnd)
        // Narrowed again before SwiftUI settled the keys.
        place.note(row(at: 270, visibleWidth: 722, contentWidth: 1002))
        place.note(row(at: 270, visibleWidth: 722, contentWidth: 992))
        place.note(row(at: 260, visibleWidth: 722, contentWidth: 992))
        place.note(row(at: 260, visibleWidth: 712, contentWidth: 992))
        #expect(place.keepsToEnd)
    }

    @Test func keepsTheSameKeyAtItsStartAsSwiftUISettlesTheKeysBeforeIOS18() {
        var place = KeyRowPlace()
        place.note(row(at: 0))
        place.rowGetsItsWidth(showsFunctionKeys: false)
        place.note(row(at: 54))
        place.note(row(at: 108))
        #expect(!place.keepsToEnd)
        place.note(row(at: 108, visibleWidth: 1022))
        place.note(row(at: 108, visibleWidth: 1022, contentWidth: 966))
        place.note(row(at: 0, visibleWidth: 1022, contentWidth: 966))
        #expect(!place.keepsToEnd)
    }

    @Test func followsTheKeysAsTheyAreScrolledBeforeIOS18() {
        var place = KeyRowPlace()
        place.note(row(at: 0))
        place.rowGetsItsWidth(showsFunctionKeys: true)
        place.note(row(at: 270))
        place.note(row(at: 250))
        place.note(row(at: 108))
        #expect(!place.keepsToEnd)
        place.note(row(at: 200))
        place.note(row(at: 270))
        #expect(place.keepsToEnd)
    }

    @Test func isAtItsEndToWithinHalfAPoint() {
        #expect(row(at: 270).isAtEnd)
        #expect(row(at: 269.6).isAtEnd)
        #expect(!row(at: 269).isAtEnd)
        #expect(row(at: 0, contentWidth: 534).isAtEnd)
    }
}
