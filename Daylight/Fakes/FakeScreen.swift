/// A screen that only remembers what it was told, for previews and tests.
@MainActor
final class FakeScreen: ScreenWaking {
    /// Each change, in order.
    private(set) var changes: [Bool] = []

    var staysAwake = false {
        didSet {
            if staysAwake != oldValue { changes.append(staysAwake) }
        }
    }
}
