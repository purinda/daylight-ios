/// The keyboards on the open desktop (section 4.4): the one on screen, with
/// its key row, and one joined to this device. It sends the Mac what they
/// type and what is held, and lets go of everything held when the desktop
/// is no longer in front.
@MainActor
final class DesktopKeys {
    /// Sends the Mac what a keyboard does.
    var send: (KeyboardInput) -> Void = { _ in }
    /// Takes the modifiers latched in the key row, which then let go.
    var takeLatched: () -> KeyModifiers = { [] }
    /// Whether the desktop is in front, with nothing over it. The keys of a
    /// keyboard joined to this device go to the Mac only while it is.
    var isInFront = false {
        didSet {
            if !isInFront { letGo() }
        }
    }
    private(set) var held = HardwareKeys()

    /// A key on a keyboard joined to this device went down, with the
    /// modifiers iOS says are held.
    func pressed(_ usage: Int, modifiers: KeyModifiers) {
        guard isInFront else { return }
        // The key row's modifiers wait for a key that types.
        let latched = HardwareKeys.modifier(of: usage) == nil ? takeLatched() : []
        held.press(usage, modifiers: modifiers, latched: latched).forEach(send)
    }

    /// A key on a keyboard joined to this device came up, or the system
    /// took it away.
    func released(_ usage: Int) {
        held.release(usage).forEach(send)
    }

    /// The on-screen keyboard or its key row typed.
    func type(_ input: KeyboardInput) {
        held.around(input).forEach(send)
    }

    /// Lets go of whatever is held.
    func letGo() {
        held.letGo().forEach(send)
    }
}
