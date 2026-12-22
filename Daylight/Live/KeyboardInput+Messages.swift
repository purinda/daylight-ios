import DaylightInput

extension KeyboardInput {
    /// The messages that type or press this on the Mac, in order.
    ///
    /// Nil if the Mac has no way to take it, and then nothing should be
    /// sent: text with a control character or a line break in it, one of
    /// the characters AppKit keeps for keys (U+F700 to U+F7FF), a single
    /// character longer than 248 bytes of UTF-8, or a function key other
    /// than F1 to F12. Return, Tab, Escape, Delete and the arrows are keys,
    /// not text, and the keyboard sends them as keys. A key of a keyboard
    /// joined to this device is sent only if a Mac keyboard has it.
    var messages: [InputMessage]? {
        switch self {
        case .text(let text):
            try? InputMessage.text(text)
        case .key(.character(let character), let modifiers):
            try? InputMessage.press(keyFor: character, modifiers: DaylightInput.KeyModifiers(modifiers))
        case .key(let key, let modifiers):
            key.usage.flatMap { try? InputMessage.press($0, modifiers: DaylightInput.KeyModifiers(modifiers)) }
        case .hardwareKey(let usage, let pressed, let modifiers):
            (try? InputMessage.key(usage, pressed: pressed, modifiers: DaylightInput.KeyModifiers(modifiers)))
                .map { [$0] }
        }
    }
}

extension MacKey {
    /// The key's USB HID usage on the keyboard page, which is how
    /// DaylightInput names a key. Nil for a character, which is typed
    /// rather than found on the keyboard, and for a function key there
    /// isn't.
    var usage: Int? {
        switch self {
        case .character: nil
        case .returnKey: 0x28
        case .escape: 0x29
        case .delete: 0x2A
        case .tab: 0x2B
        case .rightArrow: 0x4F
        case .leftArrow: 0x50
        case .downArrow: 0x51
        case .upArrow: 0x52
        // F1 is 0x3A, and the rest follow it.
        case .function(let number): (1...12).contains(number) ? 0x39 + number : nil
        }
    }
}

extension DaylightInput.KeyModifiers {
    /// The modifiers the key row latched, as DaylightInput sends them.
    init(_ modifiers: Daylight.KeyModifiers) {
        self = []
        if modifiers.contains(.shift) { insert(.shift) }
        if modifiers.contains(.control) { insert(.control) }
        if modifiers.contains(.option) { insert(.option) }
        if modifiers.contains(.command) { insert(.command) }
    }
}
