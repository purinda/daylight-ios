import Testing
@testable import Daylight

/// The desktop's extra key row: modifiers that latch for the next key, and
/// fn (section 4.4).
struct KeyRowTests {
    @Test func latchesAModifierForTheNextKeyOnly() {
        var row = KeyRow()
        row.toggle(.command)
        #expect(row.latched == .command)
        #expect(row.press(.leftArrow) == .key(.leftArrow, .command))
        #expect(row.latched.isEmpty)
        #expect(row.press(.leftArrow) == .key(.leftArrow, []))
    }

    @Test func letsGoOfALatchedModifierTappedAgain() {
        var row = KeyRow()
        row.toggle(.option)
        row.toggle(.option)
        #expect(row.latched.isEmpty)
        #expect(row.press(.escape) == .key(.escape, []))
    }

    @Test func holdsEveryLatchedModifierTogether() {
        var row = KeyRow()
        row.toggle(.control)
        row.toggle(.option)
        row.toggle(.shift)
        row.toggle(.command)
        #expect(row.press(.escape) == .key(.escape, [.control, .option, .shift, .command]))
    }

    @Test func typesTextUntilAModifierIsLatched() {
        var row = KeyRow()
        #expect(row.type("c") == .text("c"))
        row.toggle(.command)
        #expect(row.type("c") == .key(.character("c"), .command))
        #expect(row.latched.isEmpty)
        #expect(row.type("c") == .text("c"))
    }

    @Test func pressesTheNextKeyWithShiftLatched() {
        var row = KeyRow()
        row.toggle(.shift)
        #expect(row.latched == .shift)
        #expect(row.type("a") == .key(.character("a"), .shift))
        #expect(row.latched.isEmpty)
        row.toggle(.shift)
        #expect(row.press(.tab) == .key(.tab, .shift))
        row.toggle(.command)
        row.toggle(.shift)
        #expect(row.press(.rightArrow) == .key(.rightArrow, [.command, .shift]))
    }

    @Test func pressesReturnForALineBreak() {
        var row = KeyRow()
        #expect(row.type("\n") == .key(.returnKey, []))
        row.toggle(.command)
        #expect(row.type("\n") == .key(.returnKey, .command))
    }

    @Test func typesLongerTextAsItIsAndLetsModifiersGo() {
        var row = KeyRow()
        row.toggle(.command)
        #expect(row.type("Hello") == .text("Hello"))
        #expect(row.latched.isEmpty)
    }

    @Test func fnShowsTheFunctionKeysUntilTappedAgain() {
        var row = KeyRow()
        row.toggleFunctionKeys()
        #expect(row.showsFunctionKeys)
        #expect(row.press(.function(5)) == .key(.function(5), []))
        #expect(row.showsFunctionKeys)
        row.toggleFunctionKeys()
        #expect(!row.showsFunctionKeys)
    }
}
