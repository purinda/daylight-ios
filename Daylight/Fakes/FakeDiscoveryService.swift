/// Discovery that reports what it is told, for previews and tests. It never
/// looks at a real network.
@MainActor
final class FakeDiscoveryService: DiscoveryService {
    /// What a start reports at once: what is on the network now. Nil reports
    /// nothing, so the app keeps looking.
    private(set) var current: DiscoveryUpdate?
    private(set) var isLooking = false
    private(set) var startCount = 0
    private var update: (@MainActor (DiscoveryUpdate) -> Void)?

    init(_ current: DiscoveryUpdate? = nil) {
        self.current = current
    }

    func start(_ update: @escaping @MainActor (DiscoveryUpdate) -> Void) {
        self.update = update
        isLooking = true
        startCount += 1
        if let current { update(current) }
    }

    func stop() {
        update = nil
        isLooking = false
    }

    /// Reports a change on the network, as Bonjour would while looking.
    func report(_ change: DiscoveryUpdate) {
        current = change
        update?(change)
    }
}
