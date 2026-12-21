/// Preferences held in memory, for previews and tests.
@MainActor
final class FakePreferences: Preferences {
    var hasSeenWelcome: Bool
    var pointerMode: PointerMode = .trackpad
    var playsSound = true
    var pictureSettings: [MacID: PictureSettings] = [:]

    init(hasSeenWelcome: Bool = true) {
        self.hasSeenWelcome = hasSeenWelcome
    }
}
