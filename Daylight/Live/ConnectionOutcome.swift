import DaylightDirect

/// Why a desktop couldn't be opened, as DaylightDirect says it at the step
/// that failed.
enum DialFailure: Error, Equatable, Sendable {
    /// This device couldn't use the key it paired with.
    case identity
    /// No connection to the Mac was made.
    case connection(DirectConnectionError)
    /// The Mac was reached, but didn't start a desktop, or the desktop ended
    /// before its first picture.
    case launch(LaunchError)
}

/// How an attempt to open a desktop ended without one, as the app tells it.
enum ConnectionOutcome: Equatable, Sendable {
    /// One of the reasons the app has an alert for (section 4.6).
    case failed(ConnectionFailure)
    /// Local Network access is off for the app. Macs explains that, so it
    /// isn't a reason a connection failed.
    case localNetworkDenied
    /// The person gave up, or the app did.
    case cancelled
}

// Every switch below lists each case, so that a new one in DaylightDirect
// can't be built without a decision here.

extension ConnectionOutcome {
    /// What the app tells for each way DaylightDirect fails.
    ///
    /// `incompatible` asks the person to update Daylight, so it's told only
    /// when the Mac refused this device's version of the protocol, or when
    /// one end sent what the other couldn't read. Nothing else is taken for
    /// it.
    init(_ failure: DialFailure) {
        switch failure {
        // Nothing the person can do is known to help, so they are asked to
        // try again.
        case .identity: self = .failed(.noPath)
        case .connection(let error): self.init(error)
        case .launch(let error): self.init(error)
        }
    }

    init(_ error: DirectConnectionError) {
        switch error {
        case .unreachable: self = .failed(.notFound)
        case .localNetworkDenied: self = .localNetworkDenied
        case .noAnswer: self = .failed(.noAnswer)
        // The Mac answered, so it's there and allows this device, but no
        // connection that proved both ends could be opened.
        case .linkFailed: self = .failed(.noPath)
        case .failed: self.init(.identity)
        case .cancelled: self = .cancelled
        }
    }

    init(_ error: LaunchError) {
        switch error {
        case .refused(let refusal): self = .failed(ConnectionFailure(refusal))
        case .ended(let reason): self = .failed(ConnectionFailure(endedBeforeReady: reason))
        case .cancelled: self = .cancelled
        }
    }
}

extension ConnectionFailure {
    /// Why the Mac declined to start a desktop.
    init(_ refusal: LaunchRefusal) {
        switch refusal {
        case .unsupportedVersion: self = .incompatible
        case .blocked: self = .blocked
        case .busy: self = .busy
        case .invalidRequest: self = .unsupported
        // The Mac can't start a desktop now, as when it has just stopped
        // hosting.
        case .unavailable: self = .notFound
        }
    }

    /// Why a desktop ended before its first picture, when nothing has been
    /// shown that could be said to have ended.
    init(endedBeforeReady reason: EndReason) {
        switch reason {
        case .revoked: self = .blocked
        case .hostStopped: self = .notFound
        case .protocolError: self = .incompatible
        case .disconnected, .endedByHost, .mediaFailed, .timedOut: self = .noPath
        }
    }
}

extension SessionEnd {
    /// Why an open desktop ended, other than by this device's own
    /// Disconnect.
    init(_ reason: EndReason) {
        switch reason {
        case .endedByHost: self = .endedByHost
        case .revoked: self = .revoked
        case .hostStopped: self = .hostStopped
        case .disconnected, .mediaFailed, .protocolError, .timedOut: self = .lost
        }
    }
}
