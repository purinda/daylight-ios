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
            stopLooking()
        }
    }

    /// Returns once someone waits here, or once the task that asks is
    /// cancelled, as by a test's time limit.
    func untilSomeoneWaits() async {
        await withTaskCancellationHandler {
            guard waiting == nil, !Task.isCancelled else { return }
            await withCheckedContinuation { whenSomeoneWaits = $0 }
        } onCancel: {
            Task { @MainActor in self.stopLooking() }
        }
    }

    /// Lets the one that waits go on.
    func letGo() {
        waiting?.resume()
        waiting = nil
    }

    private func stopLooking() {
        whenSomeoneWaits?.resume()
        whenSomeoneWaits = nil
    }
}
