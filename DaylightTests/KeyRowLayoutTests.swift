import SwiftUI
import Testing
@testable import Daylight

/// The room the key row leaves after fn, so that it ends, as it stops
/// everywhere else, with a whole key at its start.
struct KeyRowLayoutTests {
    /// esc, tab, ⌃, ⌥, ⇧, ⌘, F1 to F12 and fn, at the standard text size.
    private let functionKeys = [CGFloat](repeating: 48, count: 19)

    @Test func leavesNoRoomWhereEveryKeyFits() {
        // esc to ⌘, the arrows and fn: 11 keys of 48 and 10 gaps of 6.
        let arrows = [CGFloat](repeating: 48, count: 11)
        #expect(KeyRowLayout.room(after: arrows, spacing: 6, visibleWidth: 672) == 0)
        #expect(KeyRowLayout.room(after: arrows, spacing: 6, visibleWidth: 588) == 0)
    }

    @Test func leavesTheRoomThatEndsTheRowAtTheStartOfAKey() {
        // fn and 11 F-keys take 642 of 672; F1 would need 54 more.
        let room = KeyRowLayout.room(after: functionKeys, spacing: 6, visibleWidth: 672)
        #expect(room == 30)
        // The row then scrolls as far as F2's start: 7 keys and gaps in.
        let keys: CGFloat = 19 * 48 + 18 * 6
        let key: CGFloat = 48 + 6
        #expect(keys + room - 672 == 7 * key)
    }

    @Test func leavesNoRoomWhereTheRowAlreadyEndsAtTheStartOfAKey() {
        #expect(KeyRowLayout.room(after: functionKeys, spacing: 6, visibleWidth: 642) == 0)
    }

    @Test func allowsForKeysOfDifferentWidths() {
        // At a large text size: esc, tab, ⌃, ⌥, ⇧, ⌘, F1 to F9, F10 to F12,
        // fn.
        let widths: [CGFloat] = [56, 52, 48, 48, 48, 48] + [CGFloat](repeating: 50, count: 9)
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

/// How wide the key row's keys are, and how far apart.
@MainActor
struct KeySizeTests {
    /// What the labels of esc to ⌘, the arrows and fn need at the standard
    /// text size, as they measure.
    private let labels: [CGFloat] = [40, 38, 31, 32, 32, 31, 30, 30, 30, 30, 30]

    @Test func keepsKeysStandardWhereTheyAllFit() {
        // 11 keys of 48 and 10 gaps of 6. iPhone SE shows 589 points.
        #expect(KeySize.fitting(labels, visibleWidth: 589) == .standard)
        #expect(KeySize.fitting(labels, visibleWidth: 588) == .standard)
    }

    @Test func narrowsKeysWhereTheyDoNotAllFit() {
        #expect(KeySize.fitting(labels, visibleWidth: 587) == .narrow)
        // iPhone SE with Display Zoom.
        #expect(KeySize.fitting(labels, visibleWidth: 490) == .narrow)
    }

    @Test func narrowsKeysWhereALabelNeedsMoreThanTheRowHasToSpare() {
        #expect(KeySize.fitting([49] + labels.dropFirst(), visibleWidth: 589) == .standard)
        #expect(KeySize.fitting([50] + labels.dropFirst(), visibleWidth: 589) == .narrow)
    }

    @Test func startsStandardBeforeTheRowIsLaidOut() {
        #expect(KeySize.fitting(labels, visibleWidth: 0) == .standard)
    }

    /// The row's keys as the app lays them out for `visibleWidth`, at the
    /// standard text size.
    private func size(ofRowShowing visibleWidth: CGFloat, functionKeys: Bool) -> CGSize {
        let row = KeyRowLayout(visibleWidth: visibleWidth) {
            ForEach(["esc", "tab", "⌃", "⌥", "⇧", "⌘"], id: \.self) { KeyButton(title: $0) {} }
            if functionKeys {
                ForEach(1...12, id: \.self) { number in
                    KeyButton(title: "F\(number)") {}
                        .layoutValue(key: IsFunctionKey.self, value: true)
                }
            } else {
                ForEach(["←", "↑", "↓", "→"], id: \.self) { KeyButton(title: $0) {} }
            }
            KeyButton(title: "fn") {}
        }
        .dynamicTypeSize(.large)
        return UIHostingController(rootView: row).sizeThatFits(in: CGSize(width: 2000, height: 2000))
    }

    /// `count` keys and the space between them.
    private func width(of count: Int, _ size: KeySize) -> CGFloat {
        CGFloat(count) * size.width + CGFloat(count - 1) * size.spacing
    }

    @Test func laysOutEveryArrowKeyStandardOnIPhoneSE() {
        #expect(size(ofRowShowing: 589, functionKeys: false).width == width(of: 11, .standard))
        #expect(width(of: 11, .standard) == 588)
    }

    @Test func laysOutTenNarrowKeysWithDisplayZoomOnIPhoneSE() {
        // Room after fn ends the row on a whole key, 10 of which fit.
        let room = 490 - width(of: 10, .narrow)
        #expect(size(ofRowShowing: 490, functionKeys: false).width == width(of: 11, .narrow) + room)
    }

    /// fn doesn't fit with F1 to F12 on any iPhone, but it's the arrows that
    /// decide how wide the keys are.
    @Test func fnDoesNotChangeTheKeysSize() {
        let standardRoom = 589 - width(of: 11, .standard)
        #expect(size(ofRowShowing: 589, functionKeys: true).width == width(of: 19, .standard) + standardRoom)
        let narrowRoom = 490 - width(of: 10, .narrow)
        #expect(size(ofRowShowing: 490, functionKeys: true).width == width(of: 19, .narrow) + narrowRoom)
    }

    /// A key takes taps wherever it's laid out, which is the row's height.
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge])
    func keysAreAsTallAsTheRow(_ textSize: DynamicTypeSize) {
        let key = KeyButton(title: "esc") {}.dynamicTypeSize(textSize)
        #expect(UIHostingController(rootView: key).sizeThatFits(in: CGSize(width: 200, height: 200)).height == 48)
    }
}
