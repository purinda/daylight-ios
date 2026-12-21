import Network

/// Reports this device's network path while discovery looks, so it can
/// check paired Macs again when the path may reach more.
@MainActor
protocol NetworkPathMonitoring: AnyObject {
    /// Starts reporting the path: the path as it is, then each update, until
    /// `stop()`.
    func start(_ update: @escaping @MainActor (NetworkPath) -> Void)

    /// Stops reporting. Nothing more is reported.
    func stop()
}

/// The path as Network's `NWPathMonitor` reports it.
@MainActor
final class SystemNetworkPaths: NetworkPathMonitoring {
    private var monitor: NWPathMonitor?
    private var update: (@MainActor (NetworkPath) -> Void)?
    /// Which start the monitor belongs to, so an update it queued before a
    /// later start isn't reported.
    private var generation = 0

    func start(_ update: @escaping @MainActor (NetworkPath) -> Void) {
        stop()
        self.update = update
        generation += 1
        let generation = generation
        // A monitor runs once, so each start makes its own.
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let reported = NetworkPath(path)
            MainActor.assumeIsolated {
                guard let self, self.generation == generation else { return }
                self.update?(reported)
            }
        }
        monitor.start(queue: .main)
        self.monitor = monitor
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        update = nil
    }
}

extension NetworkPath {
    /// The path as discovery needs it: whether it's satisfied, the names of
    /// the interfaces it can use, and its gateways as text.
    init(_ path: NWPath) {
        self.init(isSatisfied: path.status == .satisfied,
                  interfaces: Set(path.availableInterfaces.map(\.name)),
                  gateways: Set(path.gateways.map { "\($0)" }))
    }
}
