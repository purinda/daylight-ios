/// Connects to every kind of computer this device pairs with: Macs with one
/// service, and computers running Sunshine with another.
@MainActor
final class ComputerConnections: ConnectionService {
    private let macs: any ConnectionService
    private let sunshine: any ConnectionService
    private let store: any PairedHostStore

    init(macs: any ConnectionService, sunshine: any ConnectionService, store: any PairedHostStore) {
        self.macs = macs
        self.sunshine = sunshine
        self.store = store
    }

    func connect(_ route: ConnectionRoute, picture: PictureSettings,
                 ended: @escaping @MainActor (SessionEnd) -> Void) async throws -> any DesktopSession {
        // How this device paired with it decides, not what it says it is.
        if case .local(let computer) = route, let id = computer.id.hostID, store.kind(of: id) == .sunshine {
            #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
            guard DeviceBenchmark.active == nil else { throw ConnectionFailure.incompatible }
            #endif
            return try await sunshine.connect(route, picture: picture, ended: ended)
        }
        return try await macs.connect(route, picture: picture, ended: ended)
    }
}
