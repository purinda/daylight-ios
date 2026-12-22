/// The keys held down on a keyboard joined to this device, and what each
/// change to them sends to the Mac (section 4.4). A key is one press and
/// one release, however long it is held.
struct HardwareKeys: Equatable, Sendable {
    private struct Held: Equatable {
        let usage: Int
        /// The key row's modifiers it was pressed with.
        let latched: KeyModifiers
    }

    /// In the order they went down.
    private var held: [Held] = []

    /// The modifier that the key with this USB HID usage holds, or nil if
    /// it isn't a modifier key. There is one on each side of the keyboard.
    static func modifier(of usage: Int) -> KeyModifiers? {
        switch usage {
        case 0xE0, 0xE4: .control
        case 0xE1, 0xE5: .shift
        case 0xE2, 0xE6: .option
        case 0xE3, 0xE7: .command
        default: nil
        }
    }

    /// The modifiers whose keys are down.
    var modifiers: KeyModifiers {
        held.reduce(into: []) { $0.formUnion(Self.modifier(of: $1.usage) ?? []) }
    }

    /// A key went down. `modifiers` are those iOS says are held, which may
    /// have gone down before the desktop was in front, and `latched` the
    /// key row's. A modifier key takes neither: it only holds its own.
    mutating func press(_ usage: Int, modifiers: KeyModifiers = [], latched: KeyModifiers = []) -> [KeyboardInput] {
        guard !held.contains(where: { $0.usage == usage }) else { return [] }
        let isModifier = Self.modifier(of: usage) != nil
        held.append(Held(usage: usage, latched: isModifier ? [] : latched))
        let with = isModifier ? self.modifiers : self.modifiers.union(modifiers).union(latched)
        return [.hardwareKey(usage: usage, pressed: true, modifiers: with)]
    }

    /// A key came up, or the system took it away. Nothing is sent for one
    /// that isn't held, as after `letGo()`.
    mutating func release(_ usage: Int) -> [KeyboardInput] {
        guard let index = held.firstIndex(where: { $0.usage == usage }) else { return [] }
        let key = held.remove(at: index)
        return [.hardwareKey(usage: usage, pressed: false, modifiers: modifiers.union(key.latched))]
    }

    /// Releases every key, the last pressed first.
    mutating func letGo() -> [KeyboardInput] {
        held.reversed().flatMap { release($0.usage) }
    }

    /// `input` from the on-screen keyboard or the key row, with the
    /// modifier keys that are down let go of first and pressed again after
    /// it. Both say for themselves which modifiers they are typed with, and
    /// the Mac would add those it holds: Command would turn a word into
    /// shortcuts.
    func around(_ input: KeyboardInput) -> [KeyboardInput] {
        let modifierKeys = held.map(\.usage).filter { Self.modifier(of: $0) != nil }
        var keys = self
        return modifierKeys.reversed().flatMap { keys.release($0) } + [input] + modifierKeys.flatMap { keys.press($0) }
    }
}
