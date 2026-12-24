import Foundation

/// Whether a desktop is open. Only one is open at a time (A7).
enum ConnectionState: Equatable, Sendable {
    case idle
    /// "Connecting…", with Cancel.
    case connecting(MacSummary)
    /// The desktop is on screen.
    case connected(MacSummary)
    /// The session ended. The desktop screen stays behind the alert that
    /// says why until the alert is answered, with nothing of the Mac's
    /// desktop on it.
    case ended(MacSummary)
}

/// What Macs says when a connection fails or a session ends, from the
/// design's table of endings and recovery (section 4.6).
struct ConnectionAlert: Equatable, Sendable {
    enum Reason: Equatable, Sendable {
        case failed(ConnectionFailure)
        case ended(SessionEnd)
    }

    /// The action an alert offers besides OK.
    enum Retry: Equatable, Sendable {
        case tryAgain
        case reconnect
    }

    let mac: MacSummary
    let reason: Reason
    let device: DeviceKind

    var title: String {
        switch reason {
        case .failed: String(localized: "Couldn’t connect to \(mac.name)")
        case .ended(.lost): String(localized: "Connection lost")
        case .ended(.background): String(localized: "Disconnected")
        case .ended: String(localized: "Session ended")
        }
    }

    var message: String {
        let name = mac.name
        let device = device.rawValue
        switch reason {
        case .failed(.notFound):
            return Self.checkOnTheNetwork(name, mac.kind, self.device)
        case .failed(.noAnswer):
            return String(localized: "\(name) is on this network, but it didn’t answer. On \(name), open Paired Devices and check Allow Connections for this \(device), then make sure Daylight is up to date.")
        case .failed(.notOnline), .ended(.hostStopped):
            return String(localized: "Check that \(name) is hosting and both devices are online on the same account.")
        case .failed(.busy):
            return String(localized: "Another device is connected. Wait for it to disconnect and try again.")
        case .failed(.blocked), .ended(.revoked):
            return String(localized: "On \(name), open Paired Devices and check Allow Connections for this \(device).")
        case .failed(.incompatible):
            return String(localized: "Update Daylight on \(name) and this \(device), then try again.")
        case .failed(.unsupported):
            return String(localized: "Choose a supported resolution and bitrate for \(name) in Settings.")
        case .failed(.otherAppRunning):
            return String(localized: "Another app is running in Sunshine on \(name). Close it there, then try again.")
        case .failed(.desktopDidNotStart):
            return String(localized: "Sunshine couldn’t start the desktop. Check that \(name)’s display is on and that Sunshine’s Applications has one named Desktop.")
        case .failed(.notPaired):
            return String(localized: "\(name) no longer accepts this \(device). Forget \(name) in Settings, then pair with it again.")
        case .ended(.lost) where mac.kind == .sunshine:
            return Self.checkOnTheNetwork(name, mac.kind, self.device)
        case .failed(.noPath), .ended(.lost):
            return String(localized: "Check that \(name) is still hosting. If the problem continues, try another network.")
        case .ended(.endedByHost):
            return String(localized: "\(name) ended the session.")
        case .ended(.background):
            return String(localized: "Daylight disconnected from \(name) while it was in the background.")
        }
    }

    /// What to check when nothing answers on this network, while connecting
    /// or pairing.
    static func checkOnTheNetwork(_ name: String, _ kind: ComputerKind, _ device: DeviceKind) -> String {
        switch kind {
        case .mac:
            String(localized: "Check that \(name) is still hosting and on the same Wi‑Fi as this \(device.rawValue), then try again.")
        case .sunshine:
            String(localized: "Check that Sunshine is running on \(name) and that it’s on the same Wi‑Fi as this \(device.rawValue), then try again.")
        }
    }

    /// Try Again where trying again can help, Reconnect after a session
    /// that may resume, or nothing when the Mac or its owner must act first.
    var retry: Retry? {
        switch reason {
        case .failed(.notFound), .failed(.noAnswer), .failed(.notOnline), .failed(.noPath),
             .failed(.otherAppRunning), .failed(.desktopDidNotStart): .tryAgain
        case .failed: nil
        case .ended(.endedByHost), .ended(.lost), .ended(.background): .reconnect
        case .ended: nil
        }
    }
}
