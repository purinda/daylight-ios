import SwiftUI
import UIKit

/// Reads the keyboard joined to this device while the desktop is in front
/// and the on-screen keyboard is down (section 4.4). While that is up,
/// `DesktopKeyboard` reads the keys, as iOS gives them only to one view.
struct HardwareKeyboard: UIViewRepresentable {
    let keys: DesktopKeys
    let isReading: Bool

    func makeUIView(context: Context) -> KeyReadingView {
        KeyReadingView()
    }

    func updateUIView(_ view: KeyReadingView, context: Context) {
        view.keys = keys
        view.wantsKeyboard = isReading
    }

    static func dismantleUIView(_ view: KeyReadingView, coordinator: ()) {
        view.wantsKeyboard = false
    }
}

/// An invisible view that is given the keys of a keyboard joined to this
/// device while it is first responder, and passes them to `keys`. It brings
/// up no keyboard on screen itself.
class KeyReadingView: UIView {
    var keys: DesktopKeys?
    /// Whether the keyboard should be this view's.
    var wantsKeyboard = false {
        didSet { followWants() }
    }

    override var canBecomeFirstResponder: Bool { true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        followWants()
    }

    /// iOS didn't let this view have the keyboard that it should have, or
    /// took it away.
    func keyboardLost() {}

    /// Takes or gives up the keyboard once the update under way is over:
    /// SwiftUI can't take a change of first responder during one.
    private func followWants() {
        Task { @MainActor [weak self] in
            guard let self, window != nil else { return }
            if wantsKeyboard, !isFirstResponder {
                if !becomeFirstResponder() { keyboardLost() }
            } else if !wantsKeyboard, isFirstResponder {
                _ = resignFirstResponder()
            }
        }
    }

    /// Keys that are down when another view takes the keyboard come up
    /// there, if anywhere.
    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            keys?.letGo()
            if wantsKeyboard { keyboardLost() }
        }
        return resigned
    }

    // A key read here goes no further. Passed on, it would also reach iOS's
    // text input, which would type it a second time.

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for key in Self.keys(in: presses) {
            keys?.pressed(key.keyCode.rawValue, modifiers: KeyModifiers(key.modifierFlags))
        }
        let others = Self.others(in: presses)
        if !others.isEmpty { super.pressesBegan(others, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        Self.keys(in: presses).forEach { keys?.released($0.keyCode.rawValue) }
        let others = Self.others(in: presses)
        if !others.isEmpty { super.pressesEnded(others, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        Self.keys(in: presses).forEach { keys?.released($0.keyCode.rawValue) }
        let others = Self.others(in: presses)
        if !others.isEmpty { super.pressesCancelled(others, with: event) }
    }

    /// The keys among `presses`, in the order they were pressed.
    private static func keys(in presses: Set<UIPress>) -> [UIKey] {
        presses.sorted { $0.timestamp < $1.timestamp }.compactMap(\.key)
    }

    /// The presses that aren't of a keyboard's key, such as a remote's.
    private static func others(in presses: Set<UIPress>) -> Set<UIPress> {
        presses.filter { $0.key == nil }
    }
}

extension KeyModifiers {
    /// The modifiers among those iOS says are held. It also tells of Caps
    /// Lock and the keypad, which hold nothing on the Mac.
    init(_ flags: UIKeyModifierFlags) {
        self = []
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.alternate) { insert(.option) }
        if flags.contains(.command) { insert(.command) }
    }
}
