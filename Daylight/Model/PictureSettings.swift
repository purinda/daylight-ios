import Foundation

/// The picture a paired Mac sends this device, chosen in the Mac's
/// settings and stored on this device for each Mac (section 4.7).
struct PictureSettings: Codable, Hashable, Sendable {
    /// The standard rate for Sunshine and ordinary direct sessions.
    static let frameRate = 60

    var resolution: Resolution = .fullHD
    var bitrate: Bitrate = .automatic

    /// The result in one line: "1920 × 1080 · 60 fps · Automatic", or
    /// "· 20 Mbps" when manual.
    var summary: String { summary(frameRate: Self.frameRate) }

    func summary(frameRate: Int) -> String {
        // Plain digits: a pixel count never takes a thousands separator.
        let size = "\(resolution.width) × \(resolution.height)"
        if frameRate > Self.frameRate {
            switch bitrate {
            case .automatic:
                return String(localized: "\(size) · Up to \(frameRate) fps · Automatic")
            case .manual(let mbps):
                return String(localized: "\(size) · Up to \(frameRate) fps · \(mbps) Mbps")
            }
        }
        switch bitrate {
        case .automatic:
            return String(localized: "\(size) · \(Self.frameRate) fps · Automatic")
        case .manual(let mbps):
            return String(localized: "\(size) · \(Self.frameRate) fps · \(mbps) Mbps")
        }
    }
}

/// The size of the Mac's picture. The Mac app's Match Mac Display and
/// Custom sizes are left out on iPhone.
enum Resolution: String, Codable, CaseIterable, Sendable {
    case hd = "720p"
    case fullHD = "1080p"
    case qhd = "1440p"
    case uhd = "2160p"

    /// As Resolution lists it, such as "1080p Full HD".
    var name: String {
        switch self {
        case .hd: String(localized: "720p HD")
        case .fullHD: String(localized: "1080p Full HD")
        case .qhd: String(localized: "1440p QHD")
        case .uhd: String(localized: "4K UHD (2160p)")
        }
    }

    var width: Int {
        switch self {
        case .hd: 1280
        case .fullHD: 1920
        case .qhd: 2560
        case .uhd: 3840
        }
    }

    var height: Int {
        switch self {
        case .hd: 720
        case .fullHD: 1080
        case .qhd: 1440
        case .uhd: 2160
        }
    }
}

/// How fast the Mac sends its picture.
enum Bitrate: Codable, Hashable, Sendable {
    /// Daylight suggests a bitrate from the resolution and recent network
    /// conditions.
    case automatic
    /// Whole megabits per second, from 5 to 150.
    case manual(mbps: Int)

    /// What Manual allows, as on the Mac.
    static let manualRange = 5...150
    /// What Manual starts at, as the board shows it, until there is a
    /// suggestion from recent network conditions to start from.
    static let manualStart = 20

    /// Whether the bitrate is one the Mac takes.
    var isValid: Bool {
        switch self {
        case .automatic: true
        case .manual(let mbps): Self.manualRange.contains(mbps)
        }
    }
}
