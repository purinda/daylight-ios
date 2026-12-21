import Foundation

/// What the app remembers on this device between launches. Nothing here is
/// secret: the pairing key and the account session live in the Keychain.
@MainActor
protocol Preferences: AnyObject {
    /// Whether Welcome has been seen, so it shows only on the first launch.
    var hasSeenWelcome: Bool { get set }
    /// How touches drive the pointer when a desktop opens. Trackpad unless
    /// changed.
    var pointerMode: PointerMode { get set }
    /// Whether the Mac's sound plays (A13). On unless turned off.
    var playsSound: Bool { get set }
    /// Each paired Mac's picture settings, for the Macs whose settings were
    /// changed.
    var pictureSettings: [MacID: PictureSettings] { get set }
}

/// Preferences kept in the app's user defaults.
@MainActor
final class StoredPreferences: Preferences {
    private enum Key {
        static let hasSeenWelcome = "hasSeenWelcome"
        static let pointerMode = "pointerMode"
        static let playsSound = "playsSound"
        static let pictureSettings = "pictureSettings"
    }

    private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
    }

    var hasSeenWelcome: Bool {
        get { defaults.bool(forKey: Key.hasSeenWelcome) }
        set { defaults.set(newValue, forKey: Key.hasSeenWelcome) }
    }

    var pointerMode: PointerMode {
        get { defaults.string(forKey: Key.pointerMode).flatMap(PointerMode.init) ?? .trackpad }
        set { defaults.set(newValue.rawValue, forKey: Key.pointerMode) }
    }

    var playsSound: Bool {
        get { defaults.object(forKey: Key.playsSound) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.playsSound) }
    }

    /// Stored as JSON by each Mac's identity. Settings that can't be read,
    /// as after a downgrade, fall back to the defaults rather than fail.
    var pictureSettings: [MacID: PictureSettings] {
        get {
            guard let data = defaults.data(forKey: Key.pictureSettings),
                  let stored = try? JSONDecoder().decode([String: PictureSettings].self, from: data)
            else { return [:] }
            return Dictionary(uniqueKeysWithValues: stored.map { (MacID($0.key), $0.value) })
        }
        set {
            let stored = Dictionary(uniqueKeysWithValues: newValue.map { ($0.key.rawValue, $0.value) })
            // Encoding plain values can't fail; if it ever did, the old
            // settings would stay rather than be lost.
            guard let data = try? JSONEncoder().encode(stored) else { return }
            defaults.set(data, forKey: Key.pictureSettings)
        }
    }
}
