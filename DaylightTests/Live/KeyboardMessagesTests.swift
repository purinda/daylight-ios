import DaylightInput
import Testing
@testable import Daylight

/// What the desktop's keyboard sends, as DaylightInput's messages.
struct KeyboardMessagesTests {
    @Test(arguments: ["a", "Hello, world", "naïve café", "日本語", "👍🏽", " "])
    func typesTextAsItIs(_ text: String) throws {
        #expect(KeyboardInput.text(text).messages == (try InputMessage.text(text)))
    }

    @Test func textTooLongForOneMessageIsSplit() throws {
        let text = String(repeating: "é", count: 300)
        let messages = try #require(KeyboardInput.text(text).messages)
        #expect(messages.count > 1)
        #expect(messages == (try InputMessage.text(text)))
    }

    @Test(arguments: [(MacKey.returnKey, 0x28), (.escape, 0x29), (.delete, 0x2A), (.tab, 0x2B), (.rightArrow, 0x4F),
                      (.leftArrow, 0x50), (.downArrow, 0x51), (.upArrow, 0x52), (.function(1), 0x3A),
                      (.function(5), 0x3E), (.function(12), 0x45)])
    func pressesEachKeyOfTheRow(_ key: MacKey, _ usage: Int) throws {
        #expect(key.usage == usage)
        #expect(KeyboardInput.key(key, []).messages == (try InputMessage.press(usage)))
        #expect(KeyboardInput.key(key, [.command, .shift]).messages
            == (try InputMessage.press(usage, modifiers: [.command, .shift])))
    }

    @Test func everyFunctionKeyOfTheRowCanBePressed() {
        for number in 1...12 {
            #expect(KeyboardInput.key(.function(number), []).messages?.isEmpty == false)
        }
    }

    private static let modifiers: [(Daylight.KeyModifiers, DaylightInput.KeyModifiers)] = [
        (.shift, .shift), (.control, .control), (.option, .option), (.command, .command), ([], []),
        ([.control, .option, .command, .shift], [.control, .option, .command, .shift])
    ]

    @Test(arguments: modifiers)
    func holdsTheModifiersLatched(_ latched: Daylight.KeyModifiers, _ held: DaylightInput.KeyModifiers) throws {
        #expect(DaylightInput.KeyModifiers(latched) == held)
        #expect(KeyboardInput.key(.character("c"), latched).messages
            == (try InputMessage.press(keyFor: "c", modifiers: held)))
        #expect(KeyboardInput.key(.tab, latched).messages == (try InputMessage.press(0x2B, modifiers: held)))
    }

    /// Return, Tab, Escape and Delete are keys. As text, the Mac has no
    /// way to take them, so nothing is sent.
    @Test(arguments: ["\n", "a\nb", "\t", "\u{1B}", "\u{7F}", "\u{F700}", "a\u{0}"])
    func sendsNothingForTextTheMacCantTake(_ text: String) {
        #expect(KeyboardInput.text(text).messages == nil)
    }

    @Test(arguments: [0, 13, -1, 24])
    func sendsNothingForAFunctionKeyThereIsnt(_ number: Int) {
        #expect(MacKey.function(number).usage == nil)
        #expect(KeyboardInput.key(.function(number), []).messages == nil)
    }

    @Test func aCharacterHasNoPlaceOnTheKeyboardOfItsOwn() {
        #expect(MacKey.character("c").usage == nil)
    }
}
