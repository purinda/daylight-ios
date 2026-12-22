import Foundation

/// Why Daylight can't start: this device's record, which holds its pairing
/// key and its paired Macs, can't be read or made. None of them changes the
/// record.
enum StartProblem: CaseIterable, Equatable, Sendable {
    /// This device hasn't been unlocked since it restarted, so nothing can
    /// read the record yet.
    case notUnlocked
    /// The Keychain refused for another reason.
    case refused
    /// The record isn't one this app writes. Only starting again without it
    /// gets past this.
    case damaged
    /// There's no record yet, and this device couldn't make its key, or
    /// keep the one it made.
    case cannotMakeKey
}

/// What the screen in place of Macs says while Daylight can't start, from
/// the design's table (section 4.8).
struct StartMessage: Equatable, Sendable {
    let problem: StartProblem
    let device: DeviceKind

    var title: String {
        switch problem {
        case .notUnlocked: String(localized: "Unlock This \(device.rawValue)")
        case .refused: String(localized: "Couldn’t Read Your Paired Macs")
        case .damaged: String(localized: "Your Paired Macs Can’t Be Read")
        case .cannotMakeKey: String(localized: "Couldn’t Set Up Daylight")
        }
    }

    var paragraphs: [String] {
        let device = device.rawValue
        switch problem {
        case .notUnlocked:
            return [String(localized: "This \(device) hasn’t been unlocked since it restarted, so Daylight can’t read its paired Macs yet. Unlock it, then open Daylight again.")]
        case .refused:
            return [String(localized: "Your pairings haven’t been changed. Try again, or restart this \(device) if it keeps happening.")]
        case .damaged:
            return [String(localized: "This \(device)’s record of its paired Macs is damaged. Daylight hasn’t changed it."),
                    String(localized: "To use Daylight, start again with no paired Macs. You’ll need to pair every Mac with this \(device) again.")]
        case .cannotMakeKey:
            return [String(localized: "This \(device) couldn’t make the key it pairs with. Try again, or restart this \(device) if it keeps happening.")]
        }
    }
}

/// What Start Again asks, and says if it didn't work (section 4.8).
struct StartAgainAlert: Equatable, Sendable {
    enum Step: CaseIterable, Equatable, Sendable {
        /// Before removing the damaged record.
        case asks
        /// The record couldn't be removed, so it's still there.
        case failed
    }

    let step: Step
    let device: DeviceKind

    var title: String {
        switch step {
        case .asks: String(localized: "Start again with no paired Macs?")
        case .failed: String(localized: "Couldn’t start again")
        }
    }

    var message: String {
        let device = device.rawValue
        switch step {
        case .asks:
            return String(localized: "This permanently removes this \(device)’s pairings. You’ll need to pair every Mac again, and each will show this \(device) under a new name. You can remove the old one in Paired Devices on the Mac.")
        case .failed:
            return String(localized: "This \(device)’s record of its paired Macs couldn’t be removed, so nothing has changed. Try again, or restart this \(device) if it keeps happening.")
        }
    }
}
