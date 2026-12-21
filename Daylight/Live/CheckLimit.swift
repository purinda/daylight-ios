/// Lets only a few checks run at once, so looking never floods the network
/// or a Mac with requests. The rest wait their turn, in the order they came.
@MainActor
final class CheckLimit {
    private let limit: Int
    private var running = 0
    private var waiting: [(ticket: Int, turn: CheckedContinuation<Bool, Never>)] = []
    private var tickets = 0

    init(_ limit: Int) {
        precondition(limit > 0, "A limit lets at least one check run")
        self.limit = limit
    }

    /// Runs `check` once fewer than the limit are running. Skips it if the
    /// task is cancelled first.
    func run(_ check: @MainActor () async -> Void) async {
        guard await turn() else { return }
        defer { finished() }
        // The turn may also come just as the task is cancelled, before it
        // gives up its place in line.
        guard !Task.isCancelled else { return }
        await check()
    }

    /// Waits for a turn. False if the task was cancelled while it waited.
    private func turn() async -> Bool {
        // While others wait, every turn is taken, so none is free.
        if running < limit {
            running += 1
            return true
        }
        tickets += 1
        let ticket = tickets
        return await withTaskCancellationHandler {
            await withCheckedContinuation { turn in
                guard !Task.isCancelled else { return turn.resume(returning: false) }
                waiting.append((ticket, turn))
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.withdraw(ticket) }
        }
    }

    /// Passes a finished check's turn to the next in line, if any.
    private func finished() {
        if waiting.isEmpty {
            running -= 1
        } else {
            waiting.removeFirst().turn.resume(returning: true)
        }
    }

    private func withdraw(_ ticket: Int) {
        guard let index = waiting.firstIndex(where: { $0.ticket == ticket }) else { return }
        waiting.remove(at: index).turn.resume(returning: false)
    }
}
