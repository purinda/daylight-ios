import CoreGraphics
import Testing
@testable import Daylight

/// The room the key row leaves after fn, so that it ends, as it stops
/// everywhere else, with a whole key at its start.
struct KeyRowLayoutTests {
    /// esc, tab, ⌃, ⌥, ⌘, F1 to F12 and fn, at the standard text size.
    private let functionKeys = [CGFloat](repeating: 48, count: 18)

    @Test func leavesNoRoomWhereEveryKeyFits() {
        // esc to ⌘, the arrows and fn: 10 keys of 48 and 9 gaps of 6.
        let arrows = [CGFloat](repeating: 48, count: 10)
        #expect(KeyRowLayout.room(after: arrows, spacing: 6, visibleWidth: 672) == 0)
        #expect(KeyRowLayout.room(after: arrows, spacing: 6, visibleWidth: 534) == 0)
    }

    @Test func leavesTheRoomThatEndsTheRowAtTheStartOfAKey() {
        // fn and 11 F-keys take 642 of 672; F1 would need 54 more.
        let room = KeyRowLayout.room(after: functionKeys, spacing: 6, visibleWidth: 672)
        #expect(room == 30)
        // The row then scrolls as far as F2's start: 6 keys and gaps in.
        let keys: CGFloat = 18 * 48 + 17 * 6
        let key: CGFloat = 48 + 6
        #expect(keys + room - 672 == 6 * key)
    }

    @Test func leavesNoRoomWhereTheRowAlreadyEndsAtTheStartOfAKey() {
        #expect(KeyRowLayout.room(after: functionKeys, spacing: 6, visibleWidth: 642) == 0)
    }

    @Test func allowsForKeysOfDifferentWidths() {
        // At a large text size: esc, tab, ⌃, ⌥, ⌘, F1 to F9, F10 to F12, fn.
        let widths: [CGFloat] = [56, 52, 48, 48, 48] + [CGFloat](repeating: 50, count: 9)
            + [60, 60, 60] + [48]
        // fn, F12 to F10 and F9 to F4 take 48 + 180 + 300 and 9 gaps of 6,
        // or 582, of 620; F3 would need 56 more.
        #expect(KeyRowLayout.room(after: widths, spacing: 6, visibleWidth: 620) == 38)
    }

    @Test func countsAKeyThatFitsToWithinRoundingAsFitting() {
        // 15 keys of 48⅓ and their gaps take 809, but add up to a little
        // more.
        let keys = [CGFloat](repeating: 145.0 / 3, count: 16)
        #expect(keys.prefix(15).dropFirst().reduce(keys[0]) { $0 + 6 + $1 } > 809)
        #expect(KeyRowLayout.room(after: keys, spacing: 6, visibleWidth: 809) == 0)
    }

    @Test func leavesNoRoomBeforeTheRowIsLaidOut() {
        #expect(KeyRowLayout.room(after: functionKeys, spacing: 6, visibleWidth: 0) == 0)
    }
}
