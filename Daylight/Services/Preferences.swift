import Foundation

/// What the app remembers on this device between launches. Nothing here is
/// secret: the pairing key and the account session live in the Keychain.
@MainActor
protocol Preferences: AnyObject {
    /// Whether Welcome has been seen, so it shows only on the first launch.
    var hasSeenWelcome: Bool { get set }
}

/// Preferences kept in the app's user defaults.
@MainActor
final class StoredPreferences: Preferences {
    private enum Key {
        static let hasSeenWelcome = "hasSeenWelcome"
    }

    private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
    }

    var hasSeenWelcome: Bool {
        get { defaults.bool(forKey: Key.hasSeenWelcome) }
        set { defaults.set(newValue, forKey: Key.hasSeenWelcome) }
    }
}
