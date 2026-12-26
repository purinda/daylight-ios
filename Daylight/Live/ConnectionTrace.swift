#if DAYLIGHT_SESSION_DIAGNOSTICS
import DaylightDirect
import Foundation
import Network

/// Only fixed event types, timing and the app's own redacted alert text
/// cross into the diagnostic cache. Never pass a host, path or NSError.
struct ConnectionEvent: Codable, Sendable {
    enum Kind: String, Codable, Sendable {
        case attempt, local, internet, connected, cancelConnecting, lateConnection, localNetworkDenied
        case active, inactive, background, backgroundStop, toolbarStop, benchmarkStop
        case sessionReleased, sessionEnded, lateEnding, directCallback, launchCleanup
        case alertQueued, alertOffered, alertDismissed
        case offline, wifi, cellular, ethernet, otherPath
    }

    let attemptID: UUID
    let kind: Kind
    let timeMs: Int64
    var reason: String?
    var title: String?
    var message: String?

    init(_ kind: Kind, id: UUID, reason: String? = nil, alert: ConnectionAlert? = nil) {
        self.kind = kind
        attemptID = id
        timeMs = Int64(Date().timeIntervalSince1970 * 1000)
        self.reason = reason
        if let alert {
            // Render with a placeholder before localisation. Replacing a name
            // in the resulting text could miss an inflected or escaped name.
            let mac = MacSummary(id: MacID(""), name: "<computer>", kind: alert.mac.kind)
            let safe = ConnectionAlert(mac: mac, reason: alert.reason, device: alert.device)
            title = safe.title
            message = safe.message
            switch alert.reason {
            case .ended(let end): self.reason = "ended.\(end)"
            case .failed(let failure): self.reason = "failed.\(failure)"
            }
        }
    }
}

/// One observer per model, active only while connecting or streaming.
/// The app and the receiver use a fresh, local identifier for each try.
@MainActor
final class ConnectionTrace {
    #if DAYLIGHT_REFERENCE_STREAM
    var benchmark: DeviceBenchmark?
    #endif
    private(set) var id: UUID?
    private var monitor: NWPathMonitor?
    private let write: (ConnectionEvent) -> Void
    private let observePath: Bool

    init(observePath: Bool = true, write: @escaping (ConnectionEvent) -> Void = SessionLog.recordAppEvent) {
        self.observePath = observePath
        self.write = write
    }

    deinit { monitor?.cancel() }

    func begin() -> UUID {
        stopObserving()
        let attempt = UUID()
        id = attempt
        record(.attempt)
        return attempt
    }

    func dialing(_ route: ConnectionRoute) {
        guard let attempt = id else { return }
        switch route {
        case .local: record(.local)
        case .internet: record(.internet)
        }
        // Independent of discovery. This monitor never redirects traffic.
        if observePath {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let kind: ConnectionEvent.Kind
                if path.status != .satisfied { kind = .offline }
                else if path.usesInterfaceType(.cellular) { kind = .cellular }
                else if path.usesInterfaceType(.wifi) { kind = .wifi }
                else if path.usesInterfaceType(.wiredEthernet) { kind = .ethernet }
                else { kind = .otherPath }
                MainActor.assumeIsolated {
                    guard let self, self.id == attempt, self.monitor != nil else { return }
                    self.record(kind)
                }
            }
            monitor.start(queue: .main)
            self.monitor = monitor
        }
    }

    func record(_ kind: ConnectionEvent.Kind, for attempt: UUID? = nil, alert: ConnectionAlert? = nil) {
        guard let current = attempt ?? id else { return }
        let event = ConnectionEvent(kind, id: current, alert: alert)
        write(event)
        guard current == id else { return }
        #if DAYLIGHT_REFERENCE_STREAM
        benchmark?.record(event)
        #endif
        switch kind {
        case .alertQueued: stopObserving()
        case .alertDismissed, .toolbarStop, .benchmarkStop, .cancelConnecting, .localNetworkDenied:
            stopObserving()
            id = nil
        default: break
        }
    }

    func duringAttempt(_ attempt: UUID, _ operation: @MainActor () async throws -> any DesktopSession)
        async rethrows -> any DesktopSession {
        try await SessionLog.$attemptID.withValue(attempt) {
            #if DAYLIGHT_REFERENCE_STREAM
            try await DeviceBenchmark.$active.withValue(benchmark) { try await operation() }
            #else
            try await operation()
            #endif
        }
    }

    private func stopObserving() {
        monitor?.cancel()
        monitor = nil
    }
}
#endif
