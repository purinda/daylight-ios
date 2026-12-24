import GameStream
import Testing
@testable import Daylight

/// What a computer running Sunshine is sent for each thing a person does.
struct SunshineInputTests {
    private var input = SunshineInput(width: 1920, height: 1080)

    @Test mutating func keepsPartsOfAPoint() {
        #expect(input.inputs(for: .move(right: 0.6, down: -0.6)).isEmpty)
        #expect(input.inputs(for: .move(right: 0.6, down: -0.6)) == [.move(right: 1, down: -1)])
        #expect(input.inputs(for: .move(right: .nan, down: 1)).isEmpty)
        #expect(input.inputs(for: .move(right: 1e9, down: 0)) == [.move(right: .max, down: 0)])
    }

    @Test mutating func placesThePointer() {
        #expect(input.inputs(for: .place(x: 1, y: 0.5)) == [.place(column: 1919, row: 540, width: 1920, height: 1080)])
        #expect(input.inputs(for: .place(x: -3, y: 9)) == [.place(column: 0, row: 1079, width: 1920, height: 1080)])
    }

    /// What is under the pointer moves down as a wheel turns up, and to the
    /// left as one turns to the right.
    @Test mutating func scrolls() {
        #expect(input.inputs(for: .scroll(right: 0, down: 10)) == [.scroll(up: 30, right: 0)])
        #expect(input.inputs(for: .scroll(right: 10, down: 0)) == [.scroll(up: 0, right: -30)])
        #expect(input.inputs(for: .scrollNotches(right: -1, down: -1)) == [.scroll(up: -120, right: 120)])
        #expect(input.inputs(for: .scroll(right: 0, down: 0.25)).isEmpty)
        #expect(input.inputs(for: .scroll(right: 0, down: 0.25)) == [.scroll(up: 1, right: 0)])
    }

    @Test mutating func namesButtonsAndKeys() {
        #expect(PointerButton.allCases.flatMap { input.inputs(for: .button($0, pressed: true)) }
            == [.left, .right, .middle, .back, .forward].map { .button($0, pressed: true) })
        #expect(input.inputs(for: .text("Hi")) == [.text("Hi")])
        #expect(input.inputs(for: .key(.character("c"), .command)) == [.shortcut("c", .windows)])
        #expect(input.inputs(for: .key(.function(4), [.option, .control, .shift])) == [.press(usage: 0x3D, [.alt, .control, .shift])])
        #expect(input.inputs(for: .key(.function(13), [])).isEmpty)
        #expect(input.inputs(for: .hardwareKey(usage: 4, pressed: true, modifiers: .option)) == [.key(usage: 4, pressed: true, .alt)])
    }

    /// Each change to a keyboard joined to this device, as the app sends it.
    private mutating func keys(_ changes: [KeyboardInput]) -> [DesktopInput] { changes.flatMap { input.inputs(for: $0) } }

    @Test mutating func commandAloneOpensNoMenu() {
        var held = HardwareKeys()
        #expect(keys(held.press(0xE3)).isEmpty && keys(held.release(0xE3)).isEmpty)
    }

    @Test mutating func commandGoesDownWithItsFirstKey() {
        var held = HardwareKeys()
        _ = keys(held.press(0xE7))
        #expect(keys(held.press(0x08)) == [.key(usage: 0xE3, pressed: true, []), .key(usage: 0x08, pressed: true, [])])
        #expect(keys(held.release(0x08)) == [.key(usage: 0x08, pressed: false, [])])
        #expect(keys(held.press(0x15)) == [.key(usage: 0x15, pressed: true, [])])
        #expect(keys(held.letGo()) == [.key(usage: 0x15, pressed: false, []), .key(usage: 0xE3, pressed: false, [])])
    }

    @Test mutating func aLatchedWindowsKeyGoesWithTheKeyItsUsedWith() {
        var held = HardwareKeys()
        #expect(keys(held.press(0x08, latched: .command))
            == [.key(usage: 0xE3, pressed: true, []), .key(usage: 0x08, pressed: true, [])])
        #expect(keys(held.release(0x08)) == [.key(usage: 0x08, pressed: false, []), .key(usage: 0xE3, pressed: false, [])])
    }
}
