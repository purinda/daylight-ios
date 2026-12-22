import UIKit

/// Whether this device's screen may dim and lock by itself.
@MainActor
protocol ScreenWaking: AnyObject {
    /// True keeps the screen on, as while a desktop is open: nobody touches
    /// the screen while they watch it or use a keyboard or mouse. False
    /// lets it dim and lock again.
    var staysAwake: Bool { get set }
}

/// The system's own idle timer.
@MainActor
final class SystemScreen: ScreenWaking {
    var staysAwake: Bool {
        get { UIApplication.shared.isIdleTimerDisabled }
        set { UIApplication.shared.isIdleTimerDisabled = newValue }
    }
}
