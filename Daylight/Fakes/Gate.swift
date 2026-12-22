/// A place where a fake waits until it's let go, as a real service waits for
/// an answer, so a test or a scenario can look at the app meanwhile.
@MainActor
final class Gate {
    /// Whether the next to come waits. Otherwise it passes at once.
    var holds = false
    private var waiting: CheckedContinuation<Void, Never>?
    private var whenSomeoneWaits: CheckedContinuation<Void, Never>?

    /// Waits here if the gate holds. One waits at a time: a second passes at
    /// once.
    func pass() async {
        guard holds, waiting == nil else { return }
        await withCheckedContinuation { continuation in
            waiting = continuation
            whenSomeoneWaits?.resume()
            whenSomeoneWaits = nil
        }
    }

    /// Returns once someone waits here.
    func untilSomeoneWaits() async {
        guard waiting == nil else { return }
        await withCheckedContinuation { whenSomeoneWaits = $0 }
    }

    /// Lets the one that waits go on.
    func letGo() {
        waiting?.resume()
        waiting = nil
    }
}
