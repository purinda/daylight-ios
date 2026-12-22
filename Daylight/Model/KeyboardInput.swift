/// A key on the Mac's keyboard, as the desktop's key row or this device's
/// keyboard presses it (section 4.4).
enum MacKey: Hashable, Sendable {
    /// The key that types this character, as typed: "c", or "C" with Shift.
    case character(Character)
    case escape
    case tab
    case delete
    case returnKey
    case leftArrow
    case upArrow
    case downArrow
    case rightArrow
    /// F1 to F12.
    case function(Int)
}

/// The modifier keys held with a key.
struct KeyModifiers: OptionSet, Hashable, Sendable {
    let rawValue: Int

    static let control = KeyModifiers(rawValue: 1 << 0)
    static let option = KeyModifiers(rawValue: 1 << 1)
    static let command = KeyModifiers(rawValue: 1 << 2)
    static let shift = KeyModifiers(rawValue: 1 << 3)
}

/// What the desktop's keyboard sends to the Mac.
enum KeyboardInput: Hashable, Sendable {
    /// Text to type as it is, such as a letter typed with no modifier
    /// latched or a word from dictation.
    case text(String)
    /// A key pressed with modifiers held.
    case key(MacKey, KeyModifiers)
    /// A key on a keyboard joined to this device went down, or came up.
    /// `usage` says which by its place on the keyboard: its USB HID usage
    /// on the keyboard page, which iOS gives as `UIKey.keyCode`. The Mac's
    /// keyboard layout decides what it types. `modifiers` are those held
    /// once this takes effect.
    case hardwareKey(usage: Int, pressed: Bool, modifiers: KeyModifiers)
}

/// The desktop's extra key row (section 4.4). Control, Option, Shift and
/// Command latch for the next key, from the row or from the keyboard, and fn
/// shows F1 to F12 in the arrows' place.
struct KeyRow: Equatable, Sendable {
    /// The modifiers the next key is pressed with.
    private(set) var latched: KeyModifiers
    /// Whether F1 to F12 show in the arrows' place.
    private(set) var showsFunctionKeys: Bool

    init(latched: KeyModifiers = [], showsFunctionKeys: Bool = false) {
        self.latched = latched
        self.showsFunctionKeys = showsFunctionKeys
    }

    /// A modifier in the row: it latches, or lets go if it was latched.
    mutating func toggle(_ modifier: KeyModifiers) {
        latched.formSymmetricDifference(modifier)
    }

    /// fn in the row.
    mutating func toggleFunctionKeys() {
        showsFunctionKeys.toggle()
    }

    /// The latched modifiers, for a key on a keyboard joined to this device.
    /// They then let go, as after a key from the row.
    mutating func takeLatched() -> KeyModifiers {
        defer { latched = [] }
        return latched
    }

    /// A key from the row, or Delete from the keyboard, pressed with the
    /// latched modifiers, which then let go.
    mutating func press(_ key: MacKey) -> KeyboardInput {
        defer { latched = [] }
        return .key(key, latched)
    }

    /// What this device's keyboard typed. A line break presses Return, and
    /// one character with modifiers latched presses its key with them, as
    /// in Command-C. Anything else is typed as it is. The latched modifiers
    /// then let go.
    mutating func type(_ text: String) -> KeyboardInput {
        if text == "\n" { return press(.returnKey) }
        if !latched.isEmpty, text.count == 1, let character = text.first {
            return press(.character(character))
        }
        latched = []
        return .text(text)
    }
}
