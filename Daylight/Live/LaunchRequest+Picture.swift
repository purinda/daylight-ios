import DaylightDirect

extension PictureSettings {
    /// The bitrate Automatic asks for at 1080p, in megabits a second: what
    /// Manual starts at.
    static let automaticAtFullHD = Bitrate.manualStart

    /// The bitrate to ask a Mac for, in kilobits a second.
    ///
    /// Manual is what the person chose. Automatic is 20 Mbps at 1080p and
    /// in proportion to the number of pixels at other sizes, to the nearest
    /// megabit: 9, 20, 36 and 80 Mbps. The Mac treats what it's asked for
    /// as the highest it may send, and goes lower by itself when the
    /// network can't carry that.
    var kilobits: Int {
        switch bitrate {
        case .manual(let mbps):
            return mbps * 1000
        case .automatic:
            return automaticKilobits
        }
    }

    var automaticKilobits: Int {
        let fullHD = Resolution.fullHD.width * Resolution.fullHD.height
        let megabits = (resolution.width * resolution.height * Self.automaticAtFullHD + fullHD / 2) / fullHD
        return megabits * 1000
    }
}

extension LaunchRequest {
    /// The desktop that `picture` asks a Mac for, at the rate the display
    /// supports, starting at the bitrate it may go up to, as the Mac client
    /// asks. HEVC is allowed only if `allowsHEVC`, which is for a device
    /// that decodes it in hardware.
    ///
    /// Ask for sound only when enabled. The Mac decides whether to send
    /// it and which clipboard and file directions to allow for this device.
    ///
    /// Nil if the bitrate isn't one the Mac takes.
    init?(_ picture: PictureSettings, allowsHEVC: Bool, playsSound: Bool,
          display: PictureDisplay = .standard, local: Bool = true) {
        #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
        if DeviceBenchmark.active != nil {
            // Never send this request through a kit speaking the normal
            // control protocol, even if the app was built with the flag.
            guard LaunchRequest.referenceControlVersion == 0xf2, let request = DeviceBenchmark.request else {
                return nil
            }
            self = request
            return
        }
        #endif
        guard picture.bitrate.isValid else { return nil }
        self.init(width: picture.resolution.width, height: picture.resolution.height,
                  frameRate: display.frameRate(for: picture, kind: .mac, local: local),
                  allowsHEVC: allowsHEVC, audio: playsSound,
                  startBitrate: picture.kilobits, maximumBitrate: picture.kilobits, sharing: .all)
    }
}
