import Testing
@testable import Daylight

/// Only a few of discovery's checks run at once, and the rest wait their
/// turn, in the order they came.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct CheckLimitTests {
    @Test func runsChecksBeyondTheLimitAsOthersFinishInTheOrderTheyCame() async throws {
        let limit = CheckLimit(2)
        let log = CheckLog()
        let gates = [Promise<Void>(), Promise<Void>()]
        let started = [Promise<Void>(), Promise<Void>()]
        // Two checks take the turns, and keep them until their gates open.
        let first = (0..<2).map { index in
            Task {
                await limit.run {
                    log.started("first \(index)")
                    started[index].fulfil(())
                    try? await gates[index].value
                    log.finished()
                }
            }
        }
        for check in started { try await check.value }
        #expect(Set(log.ran) == ["first 0", "first 1"])

        // Three more come, each asking for a turn as it's logged.
        let asked = Promise<Void>()
        let more = ["a", "b", "c"].map { name in
            Task {
                log.ask(name, allAsked: 3, then: asked)
                await limit.run {
                    log.started(name)
                    log.finished()
                }
            }
        }
        try await asked.value
        #expect(log.ran.count == 2)

        // As one turn comes free, the three take it in turn.
        gates[0].fulfil(())
        for check in more { await check.value }
        #expect(Array(log.ran.dropFirst(2)) == log.asked)
        #expect(log.mostAtOnce == 2)

        gates[1].fulfil(())
        for check in first { await check.value }
        // Every turn is free again.
        await limit.run { log.started("last") }
        #expect(log.ran.last == "last")
    }

    @Test func skipsACheckWhoseTaskIsCancelledWhileItWaits() async throws {
        let limit = CheckLimit(1)
        let log = CheckLog()
        let gate = Promise<Void>()
        let started = Promise<Void>()
        let first = Task {
            await limit.run {
                started.fulfil(())
                try? await gate.value
            }
        }
        try await started.value

        let asked = Promise<Void>()
        let ended = Promise<Void>()
        let cancelled = Task {
            log.ask("cancelled", allAsked: 1, then: asked)
            await limit.run { log.started("cancelled") }
            ended.fulfil(())
        }
        try await asked.value
        cancelled.cancel()
        // It gives up its place in line at once, while the first check still
        // has the turn.
        try await ended.value

        let next = Task { await limit.run { log.started("next") } }
        gate.fulfil(())
        await first.value
        await next.value
        #expect(log.ran == ["next"])
    }

    @Test func skipsACheckWhoseTurnComesJustAsItsTaskIsCancelled() async throws {
        let limit = CheckLimit(1)
        let log = CheckLog()
        let gate = Promise<Void>()
        let started = Promise<Void>()
        let first = Task {
            await limit.run {
                started.fulfil(())
                try? await gate.value
            }
        }
        try await started.value

        let asked = Promise<Void>()
        let cancelled = Task {
            log.ask("cancelled", allAsked: 1, then: asked)
            await limit.run { log.started("cancelled") }
        }
        try await asked.value
        // The first check hands its turn on just as the waiting check's task
        // is cancelled.
        gate.fulfil(())
        cancelled.cancel()
        await first.value
        await cancelled.value
        await limit.run { log.started("next") }
        #expect(log.ran == ["next"])
    }

    @Test func skipsACheckWhoseTaskIsCancelledBeforeItAsks() async {
        let limit = CheckLimit(1)
        let log = CheckLog()
        let check = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await limit.run { log.started("cancelled") }
        }
        await check.value
        await limit.run { log.started("next") }
        #expect(log.ran == ["next"])
    }
}

/// What checks under a limit did, in order.
@MainActor
private final class CheckLog {
    /// The checks that asked for a turn, in order.
    private(set) var asked: [String] = []
    /// The checks that ran, in the order they started.
    private(set) var ran: [String] = []
    /// The most checks that ran at once.
    private(set) var mostAtOnce = 0
    private var running = 0

    /// Logs a check asking for a turn, and fulfils `then` once `allAsked`
    /// have. A check that asks for its turn in the same step can't be
    /// overtaken by a later one.
    func ask(_ name: String, allAsked: Int, then: Promise<Void>) {
        asked.append(name)
        if asked.count == allAsked { then.fulfil(()) }
    }

    func started(_ name: String) {
        ran.append(name)
        running += 1
        mostAtOnce = max(mostAtOnce, running)
    }

    func finished() {
        running -= 1
    }
}
