import Testing
@testable import Daylight

/// What the keys held on a keyboard joined to this device send.
struct HardwareKeysTests {
    private static let a = 0x04, c = 0x06, space = 0x2C
    private static let control = 0xE0, shift = 0xE1, option = 0xE2, command = 0xE3
    private static let rightShift = 0xE5

    private func down(_ usage: Int, _ modifiers: KeyModifiers = []) -> KeyboardInput {
        .hardwareKey(usage: usage, pressed: true, modifiers: modifiers)
    }

    private func up(_ usage: Int, _ modifiers: KeyModifiers = []) -> KeyboardInput {
        .hardwareKey(usage: usage, pressed: false, modifiers: modifiers)
    }

    @Test func aKeyIsOnePressAndOneReleaseHoweverLongItIsHeld() {
        var keys = HardwareKeys()
        #expect(keys.press(Self.a) == [down(Self.a)])
        #expect(keys.press(Self.a) == [])
        #expect(keys.release(Self.a) == [up(Self.a)])
        #expect(keys.release(Self.a) == [])
        #expect(keys == HardwareKeys())
    }

    @Test func aKeyCarriesTheModifiersHeldOnceItTakesEffect() {
        var keys = HardwareKeys()
        #expect(keys.press(Self.command, modifiers: .command) == [down(Self.command, .command)])
        #expect(keys.press(Self.shift, modifiers: [.command, .shift]) == [down(Self.shift, [.command, .shift])])
        #expect(keys.press(Self.c, modifiers: [.command, .shift]) == [down(Self.c, [.command, .shift])])
        #expect(keys.release(Self.command) == [up(Self.command, .shift)])
        #expect(keys.release(Self.c) == [up(Self.c, .shift)])
        #expect(keys.release(Self.shift) == [up(Self.shift)])
    }

    @Test func aModifierIsHeldUntilTheKeysOfBothSidesAreUp() {
        var keys = HardwareKeys()
        _ = keys.press(Self.shift)
        _ = keys.press(Self.rightShift)
        #expect(keys.release(Self.shift) == [up(Self.shift, .shift)])
        #expect(keys.modifiers == .shift)
        #expect(keys.release(Self.rightShift) == [up(Self.rightShift)])
        #expect(keys.modifiers == [])
    }

    @Test(arguments: [(0xE0, KeyModifiers.control), (0xE1, .shift), (0xE2, .option), (0xE3, .command),
                      (0xE4, .control), (0xE5, .shift), (0xE6, .option), (0xE7, .command)])
    func knowsTheModifierKeysOfBothSides(_ usage: Int, _ modifier: KeyModifiers) {
        #expect(HardwareKeys.modifier(of: usage) == modifier)
        #expect(HardwareKeys.modifier(of: Self.a) == nil)
    }

    /// Command went down over a sheet, which then closed: iOS still says
    /// that it's held.
    @Test func aModifierHeldSinceBeforeTheDesktopWasInFrontCounts() {
        var keys = HardwareKeys()
        #expect(keys.press(Self.c, modifiers: .command) == [down(Self.c, .command)])
        #expect(keys.release(Self.command) == [])
    }

    @Test func aLatchedModifierIsHeldWithTheKeyFromItsPressToItsRelease() {
        var keys = HardwareKeys()
        _ = keys.press(Self.shift)
        #expect(keys.press(Self.c, latched: .command) == [down(Self.c, [.command, .shift])])
        #expect(keys.press(Self.a) == [down(Self.a, .shift)])
        #expect(keys.release(Self.c) == [up(Self.c, [.command, .shift])])
        #expect(keys.modifiers == .shift)
    }

    @Test func lettingGoReleasesEveryKeyTheLastPressedFirst() {
        var keys = HardwareKeys()
        _ = keys.press(Self.command)
        _ = keys.press(Self.c)
        #expect(keys.letGo() == [up(Self.c, .command), up(Self.command)])
        #expect(keys == HardwareKeys())
        // The person lifts them after that.
        #expect(keys.release(Self.c) == [] && keys.release(Self.command) == [])
        #expect(keys.letGo() == [])
    }

    @Test(arguments: [KeyboardInput.text("hello"), .key(.tab, .command)])
    func whatTheOnScreenKeyboardTypesIsSentWithNoModifierKeyDown(_ input: KeyboardInput) {
        var keys = HardwareKeys()
        #expect(keys.around(input) == [input])
        _ = keys.press(Self.a)
        #expect(keys.around(input) == [input])
        _ = keys.press(Self.option)
        _ = keys.press(Self.shift)
        let before = keys
        #expect(keys.around(input) == [
            up(Self.shift, .option), up(Self.option), input, down(Self.option, .option),
            down(Self.shift, [.option, .shift])
        ])
        // They are held as before.
        #expect(keys == before)
    }

    /// Any run of presses, releases and typing: no key is pressed twice or
    /// released unless it is down, and nothing is down at the end.
    @Test(arguments: 0..<200)
    func nothingStaysHeldWhateverIsPressed(_ seed: UInt64) {
        var random = SeededGenerator(seed: seed)
        let usages = [Self.a, Self.c, Self.space, Self.control, Self.shift, Self.option, Self.command, Self.rightShift]
        var keys = HardwareKeys()
        var down: Set<Int> = []
        func take(_ inputs: [KeyboardInput]) {
            for input in inputs {
                switch input {
                case .hardwareKey(let usage, true, _):
                    #expect(down.insert(usage).inserted, "\(usage) pressed twice")
                case .hardwareKey(let usage, false, _):
                    #expect(down.remove(usage) != nil, "\(usage) released, but not down")
                case .text, .key:
                    #expect(down.allSatisfy { HardwareKeys.modifier(of: $0) == nil }, "typed with a modifier down")
                }
            }
        }
        for _ in 0..<60 {
            let usage = usages.randomElement(using: &random)!
            switch Int.random(in: 0..<10, using: &random) {
            case 0..<5: take(keys.press(usage, latched: Bool.random(using: &random) ? .command : []))
            case 5..<8: take(keys.release(usage))
            case 8: take(keys.around(.text("a")))
            default: take(keys.letGo())
            }
        }
        take(keys.letGo())
        #expect(down.isEmpty)
        #expect(keys == HardwareKeys())
    }
}
