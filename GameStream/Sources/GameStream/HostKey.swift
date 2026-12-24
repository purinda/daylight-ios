/// A key as GameStream names it: the Win32 virtual key at its place on a US
/// keyboard. The computer's own layout decides what it types.
struct HostKey: Hashable, Sendable {
    let code: UInt8
    /// Tells the keys apart that share a code or a place, such as the
    /// arrows from those on the number pad.
    let isExtended: Bool

    init(_ code: UInt8, extended: Bool = false) {
        self.code = code
        isExtended = extended
    }

    static let control = HostKey(0xA2)
    static let alt = HostKey(0xA4)
    static let shift = HostKey(0xA0)
    static let windows = HostKey(0x5B, extended: true)

    /// The modifiers in the order a chord presses them.
    static let modifiers: [(key: HostKey, flag: DesktopInput.Modifiers)] = [
        (.control, .control), (.alt, .alt), (.shift, .shift), (.windows, .windows),
    ]

    /// What holding this key does, if it's a modifier.
    var modifier: DesktopInput.Modifiers {
        switch code {
        case 0xA0, 0xA1: .shift
        case 0xA2, 0xA3: .control
        case 0xA4, 0xA5: .alt
        case 0x5B, 0x5C: .windows
        default: []
        }
    }

    /// The key with this USB HID usage on the keyboard page, or nil if a PC
    /// has none.
    init?(usage: Int) {
        guard let key = Self.usages[usage] else { return nil }
        self = key
    }

    private static let usages: [Int: HostKey] = {
        var keys: [Int: HostKey] = [:]
        func add(_ first: Int, _ codes: [UInt8], extended: Bool = false) {
            for (offset, code) in codes.enumerated() { keys[first + offset] = HostKey(code, extended: extended) }
        }
        add(0x04, Array(0x41...0x5A)) // A to Z
        add(0x1E, Array(0x31...0x39) + [0x30]) // 1 to 9, 0
        // Return, Escape, Delete, Tab, Space
        add(0x28, [0x0D, 0x1B, 0x08, 0x09, 0x20])
        // - = [ ] \ and the ISO key beside Return, ; ' ` , . /
        add(0x2D, [0xBD, 0xBB, 0xDB, 0xDD, 0xDC, 0xDC, 0xBA, 0xDE, 0xC0, 0xBC, 0xBE, 0xBF])
        add(0x39, [0x14]) // Caps Lock
        add(0x3A, Array(0x70...0x7B)) // F1 to F12
        add(0x46, [0x2C], extended: true) // Print Screen
        add(0x47, [0x91, 0x13]) // Scroll Lock, Pause
        // Insert, Home, Page Up, Forward Delete, End, Page Down
        add(0x49, [0x2D, 0x24, 0x21, 0x2E, 0x23, 0x22], extended: true)
        add(0x4F, [0x27, 0x25, 0x28, 0x26], extended: true) // right, left, down, up
        // The number pad: Num Lock, / * - + Enter, 1 to 9, 0 and .
        add(0x53, [0x90])
        add(0x54, [0x6F], extended: true)
        add(0x55, [0x6A, 0x6D, 0x6B])
        add(0x58, [0x0D], extended: true)
        add(0x59, Array(0x61...0x69) + [0x60, 0x6E])
        add(0x64, [0xE2]) // The ISO key beside Shift
        add(0x65, [0x5D], extended: true) // Menu
        add(0x67, [0xBB]) // = on the number pad
        add(0x68, Array(0x7C...0x87)) // F13 to F24
        // Left Control, Shift, Alt and Windows, then the right ones
        add(0xE0, [0xA2, 0xA0, 0xA4])
        add(0xE3, [0x5B], extended: true)
        add(0xE4, [0xA3], extended: true)
        add(0xE5, [0xA1])
        add(0xE6, [0xA5, 0x5C], extended: true)
        return keys
    }()

    /// The key that types `character` on a US keyboard, and whether it needs
    /// Shift. Nil if none does.
    static func typing(_ character: Character) -> (key: HostKey, shift: Bool)? {
        character.asciiValue.flatMap { typed[$0] }
    }

    private static let typed: [UInt8: (HostKey, Bool)] = {
        // Keys that follow one another, plain and with Shift.
        let rows: [(UInt8, String, String)] = [
            (0x41, "abcdefghijklmnopqrstuvwxyz", "ABCDEFGHIJKLMNOPQRSTUVWXYZ"),
            (0x30, "0123456789", ")!@#$%^&*("),
            (0xBA, ";=,-./`", ":+<_>?~"),
            (0xDB, "[\\]'", "{|}\""),
            (0x20, " ", " "),
        ]
        var keys: [UInt8: (HostKey, Bool)] = [:]
        for (first, plain, shifted) in rows {
            for (offset, pair) in zip(plain.utf8, shifted.utf8).enumerated() {
                let key = HostKey(first + UInt8(offset))
                keys[pair.1] = (key, true)
                keys[pair.0] = (key, false)
            }
        }
        return keys
    }()
}
