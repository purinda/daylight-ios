/// What a person does on this device, for the computer to do.
public enum DesktopInput: Equatable, Sendable {
    /// Moves the pointer by whole points.
    case move(right: Int16, down: Int16)
    /// Puts the pointer at this pixel of a picture of `width` by `height`.
    case place(column: Int16, row: Int16, width: Int16, height: Int16)
    case button(Button, pressed: Bool)
    /// Scrolls up and to the right, where 120 is one notch of a wheel.
    case scroll(up: Int16, right: Int16)
    /// A key of a keyboard joined to this device went down or came up.
    /// `usage` is its USB HID usage. `modifiers` are those to press it
    /// with, whether or not their own keys are down.
    case key(usage: Int, pressed: Bool, Modifiers)
    /// Presses a key and lets go of it, with modifiers held meanwhile.
    case press(usage: Int, Modifiers)
    /// Presses the key that types this character on a US keyboard, with
    /// modifiers held meanwhile, as for Ctrl-C. A letter's case is ignored.
    case shortcut(Character, Modifiers)
    /// Types text as it is.
    case text(String)

    public enum Button: Int32, Sendable {
        case left = 1, middle, right, back, forward
    }

    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        // The library's own flags.
        public static let shift = Modifiers(rawValue: 0x01)
        public static let control = Modifiers(rawValue: 0x02)
        public static let alt = Modifiers(rawValue: 0x04)
        /// The Windows key, or Super on Linux.
        public static let windows = Modifiers(rawValue: 0x08)
    }
}
