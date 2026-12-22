/// Sleeps that end when a test says or, as `Task.sleep` does, with
/// `CancellationError` once their task is cancelled, before or during the
/// sleep.
@MainActor
final class Sleeps {
    /// How long each sleep was for, in the order they started.
    private(set) var durations: [Duration] = []
    private var sleeps: [Promise<Void>] = []
    /// Waits for a number of sleeps to have started.
    private var starts: [(count: Int, started: Promise<Void>)] = []

    func sleep(_ duration: Duration) async throws {
        let sleep = Promise<Void>()
        sleeps.append(sleep)
        durations.append(duration)
        for start in starts where durations.count >= start.count {
            start.started.fulfil(())
        }
        starts.removeAll { durations.count >= $0.count }
        try await sleep.value
    }

    /// Ends every sleep still going.
    func endAll() {
        for sleep in sleeps { sleep.fulfil(()) }
    }

    /// Returns once `count` sleeps have started, whichever task started
    /// them.
    func waitUntilStarted(_ count: Int) async throws {
        guard durations.count < count else { return }
        let started = Promise<Void>()
        starts.append((count, started))
        try await started.value
    }
}
