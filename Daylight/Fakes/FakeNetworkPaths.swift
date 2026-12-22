/// A network path that changes only when it's told to, for previews and
/// tests. It never looks at the real network.
@MainActor
final class FakeNetworkPaths: NetworkPathMonitoring {
    private(set) var path: NetworkPath
    private var update: (@MainActor (NetworkPath) -> Void)?

    var isWatched: Bool { update != nil }

    init(_ path: NetworkPath = NetworkPath(isSatisfied: true, interfaces: ["en0"], gateways: ["192.168.1.1"])) {
        self.path = path
    }

    func start(_ update: @escaping @MainActor (NetworkPath) -> Void) {
        self.update = update
        update(path)
    }

    func stop() {
        update = nil
    }

    /// Moves this device to `path`, reporting it as while it's watched.
    func change(to path: NetworkPath) {
        self.path = path
        update?(path)
    }
}
