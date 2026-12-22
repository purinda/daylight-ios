import UIKit

/// A made-up press of a hardware keyboard's key, or of a button that isn't
/// a key, for a view's tests.
final class StandInPress: UIPress {
    private final class StandInKey: UIKey {
        private let usage: UIKeyboardHIDUsage
        private let flags: UIKeyModifierFlags

        init(_ usage: UIKeyboardHIDUsage, _ flags: UIKeyModifierFlags) {
            self.usage = usage
            self.flags = flags
            super.init()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("This key is made in code.")
        }

        override var keyCode: UIKeyboardHIDUsage { usage }
        override var modifierFlags: UIKeyModifierFlags { flags }
    }

    private let made: UIKey?
    private let time: TimeInterval

    /// Nil for `usage` is a button that isn't a key.
    @MainActor
    init(_ usage: UIKeyboardHIDUsage?, _ flags: UIKeyModifierFlags = [], time: TimeInterval = 0) {
        made = if let usage { StandInKey(usage, flags) } else { nil }
        self.time = time
        super.init()
    }

    override var key: UIKey? { made }
    override var timestamp: TimeInterval { time }
}
