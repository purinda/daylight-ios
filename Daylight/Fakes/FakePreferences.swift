/// Preferences held in memory, for previews and tests.
@MainActor
final class FakePreferences: Preferences {
    var hasSeenWelcome: Bool

    init(hasSeenWelcome: Bool = true) {
        self.hasSeenWelcome = hasSeenWelcome
    }
}
