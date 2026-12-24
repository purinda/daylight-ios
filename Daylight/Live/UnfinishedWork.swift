import UIKit

/// Time to finish something once the app has left the front.
@MainActor
protocol BackgroundTime {
    /// Asks for some. `expired` is called if it runs out before `end`,
    /// which has to be called then too.
    func begin(expired: @escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier
    func end(_ task: UIBackgroundTaskIdentifier)
}

struct SystemBackgroundTime: BackgroundTime {
    func begin(expired: @escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier {
        UIApplication.shared.beginBackgroundTask(withName: "End the desktop", expirationHandler: expired)
    }

    func end(_ task: UIBackgroundTaskIdentifier) { UIApplication.shared.endBackgroundTask(task) }
}

/// Keeps the app running when it leaves the front until a desktop has
/// ended properly: its keys let go of, and the computer told. Otherwise iOS
/// could stop the app halfway, and the computer would go on.
@MainActor
final class UnfinishedWork {
    private let time: any BackgroundTime
    private let finish: @Sendable () async -> Void
    private let center: NotificationCenter
    /// Set once, as this is made.
    private nonisolated(unsafe) var observer: (any NSObjectProtocol)?
    private var isUnfinished = false
    private var task: UIBackgroundTaskIdentifier?

    /// `finish` returns once there's nothing left to do.
    init(time: any BackgroundTime, center: NotificationCenter, finish: @escaping @Sendable () async -> Void) {
        self.time = time
        self.center = center
        self.finish = finish
        observer = center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.leftTheFront() }
        }
    }

    deinit {
        if let observer { center.removeObserver(observer) }
    }

    /// There may be something to finish from now on.
    func begin() { isUnfinished = true }

    private func leftTheFront() {
        guard isUnfinished, task == nil else { return }
        let task = time.begin { [weak self] in self?.end() }
        guard task != .invalid else { return }
        self.task = task
        isUnfinished = false
        Task {
            // The app ends its desktop as it leaves the front, which may
            // be just after this.
            await Task.yield()
            await finish()
            end()
        }
    }

    private func end() {
        guard let task else { return }
        self.task = nil
        time.end(task)
    }
}
