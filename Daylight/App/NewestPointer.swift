import os

/// Brings where a computer says its pointer is to the main actor, from
/// whichever thread it comes on. A place that comes while one waits takes
/// its place, so a busy main actor falls behind by one place at most, and
/// nothing that gives a place waits.
final class NewestPointer: Sendable {
    private let waiting = OSAllocatedUnfairLock<ReportedPointer?>(initialState: nil)
    private let take: @MainActor @Sendable (ReportedPointer) -> Void

    init(_ take: @escaping @MainActor @Sendable (ReportedPointer) -> Void) {
        self.take = take
    }

    func came(_ place: ReportedPointer) {
        let isAwaited = waiting.withLock { waiting in
            defer { waiting = place }
            return waiting != nil
        }
        guard !isAwaited else { return }
        Task { @MainActor in
            let newest = waiting.withLock { waiting in
                defer { waiting = nil }
                return waiting
            }
            if let newest { take(newest) }
        }
    }
}
