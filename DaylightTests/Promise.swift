/// A value a test waits for, given once by something the test set going,
/// such as a callback. Unlike a bare continuation, the wait ends with
/// `CancellationError` once the waiting task is cancelled, as by a time
/// limit, so a value that never comes fails the test instead of stalling
/// the run.
@MainActor
final class Promise<Value: Sendable> {
    private var outcome: Result<Value, any Error>?
    private var waiter: CheckedContinuation<Value, any Error>?

    /// Gives the value. Only the first outcome counts: a value given after
    /// another, or after the wait was cancelled, is ignored.
    func fulfil(_ value: Value) {
        settle(.success(value))
    }

    /// The value, once it's given. One task waits for it at a time.
    var value: Value {
        get async throws {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    if let outcome {
                        continuation.resume(with: outcome)
                    } else if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        precondition(waiter == nil, "One task waits for a promise at a time.")
                        waiter = continuation
                    }
                }
            } onCancel: {
                Task { @MainActor in self.settle(.failure(CancellationError())) }
            }
        }
    }

    private func settle(_ result: Result<Value, any Error>) {
        guard outcome == nil else { return }
        outcome = result
        waiter?.resume(with: result)
        waiter = nil
    }
}
