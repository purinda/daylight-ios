/// A manual bitrate as a Mac's settings edit it. What is typed is a draft,
/// apart from the saved bitrate, until typing ends. Then it's saved if it
/// is whole Mbps from 5 to 150, as in the Mac app.
struct BitrateDraft: Equatable, Sendable {
    /// What the Mbps field shows.
    var text: String

    /// A draft of `saved`: its Mbps when manual, or where Manual starts.
    init(_ saved: Bitrate) {
        switch saved {
        case .automatic: text = String(Bitrate.manualStart)
        case .manual(let mbps): text = String(mbps)
        }
    }

    /// The manual bitrate typed, or nil while the text isn't whole Mbps
    /// from 5 to 150.
    var bitrate: Bitrate? {
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && $0.isNumber }), let mbps = Int(text) else {
            return nil
        }
        let bitrate = Bitrate.manual(mbps: mbps)
        return bitrate.isValid ? bitrate : nil
    }

    /// Manual is chosen: returns the bitrate to save. That is what was
    /// typed, if it is valid, or else where Manual starts, which the field
    /// then shows.
    mutating func chooseManual() -> Bitrate {
        if let bitrate { return bitrate }
        self = BitrateDraft(.automatic)
        return .manual(mbps: Bitrate.manualStart)
    }

    /// Typing has ended: returns the bitrate typed, to save, if it's valid
    /// and isn't `saved` already, and shows it as it will be saved. Text
    /// that isn't valid goes back to `saved`, the bitrate saved before
    /// typing began.
    mutating func finishTyping(saved: Bitrate) -> Bitrate? {
        guard let bitrate else {
            self = BitrateDraft(saved)
            return nil
        }
        self = BitrateDraft(bitrate)
        return bitrate == saved ? nil : bitrate
    }
}
