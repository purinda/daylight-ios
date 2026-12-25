import AVFAudio
import os

/// Sound that comes from a computer, and plays once it's told to.
protocol SoundStream: AnyObject, Sendable {
    /// Plays from now on, afresh if it already did. False if it can't.
    func start() -> Bool
    func stop()
}

/// Owns playback for the lifetime of an open desktop. Closing or dropping
/// the session releases the output even if the screen still holds a picture.
final class DesktopPlayback: Sendable {
    private let stream: any SoundStream
    private let sound: DesktopSound

    init?(_ stream: (any SoundStream)?, on sound: DesktopSound) {
        guard let stream else { return nil }
        self.stream = stream
        self.sound = sound
        sound.play(stream)
    }

    deinit { sound.stop(stream) }
}

/// The part of the app's audio session that a desktop's sound needs.
protocol SoundOutput: Sendable {
    /// Takes the output for playing, which pauses other apps' audio.
    func activate() throws
    /// Gives it back.
    func deactivate()
}

/// Plays one desktop's sound at a time as a video app does (A13): whatever
/// the silent switch says, and in place of other audio. A call or an alarm
/// pauses it. So does unplugging headphones, so that nobody nearby hears
/// it, until others are connected or a desktop is opened again.
///
/// Everything happens on its own queue, since the audio session can take a
/// while.
final class DesktopSound: @unchecked Sendable {
    private let output: any SoundOutput
    private let queue = DispatchQueue(label: "org.nerdstorm.daylight.ios.sound", qos: .userInitiated)
    private let center: NotificationCenter
    private var observers: [any NSObjectProtocol] = []
    // These belong to `queue`.
    private var stream: (any SoundStream)?
    private var ownsOutput = false
    private var isInterrupted = false
    private var isUnplugged = false

    init(output: any SoundOutput = SystemSoundOutput(), center: NotificationCenter = .default) {
        self.output = output
        self.center = center
        observe(AVAudioSession.interruptionNotification) { sound, info in
            guard let kind = (info[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init) else { return }
            let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            sound.interrupted(kind == .began, resumes: options.contains(.shouldResume))
        }
        observe(AVAudioSession.routeChangeNotification) { sound, info in
            switch (info[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init) {
            case .oldDeviceUnavailable: sound.unplugged(true)
            case .newDeviceAvailable: sound.unplugged(false)
            default: break
            }
        }
        // Every audio object is dead after this, and starts afresh.
        observe(AVAudioSession.mediaServicesWereResetNotification) { sound, _ in sound.goOn() }
    }

    deinit { observers.forEach(center.removeObserver) }

    /// Plays `stream`, in place of any other.
    func play(_ stream: any SoundStream) {
        queue.async { [self] in
            self.stream?.stop()
            self.stream = stream
            (isInterrupted, isUnplugged) = (false, false)
            goOn()
        }
    }

    /// Stops `stream`, if it's the one that plays, and gives the output
    /// back.
    func stop(_ stream: any SoundStream) {
        queue.async { [self] in
            guard self.stream === stream else { return }
            self.stream = nil
            stream.stop()
            releaseOutput()
        }
    }

    /// Returns once what was asked for before is done.
    func untilIdle() async {
        await withCheckedContinuation { done in queue.async { done.resume() } }
    }

    private func observe(_ name: Notification.Name, _ change: @escaping @Sendable (DesktopSound, [AnyHashable: Any]) -> Void) {
        observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] notification in
            guard let self else { return }
            nonisolated(unsafe) let info = notification.userInfo ?? [:]
            queue.async { change(self, info) }
        })
    }

    private func interrupted(_ isInterrupted: Bool, resumes: Bool) {
        // Without word that it may resume, what interrupted it goes on, as
        // music that was started in Control Center.
        self.isInterrupted = isInterrupted || !resumes
        if isInterrupted { stream?.stop() } else { goOn() }
    }

    private func unplugged(_ isUnplugged: Bool) {
        guard isUnplugged != self.isUnplugged else { return }
        self.isUnplugged = isUnplugged
        if isUnplugged { stream?.stop() } else { goOn() }
    }

    private func goOn() {
        guard let stream, !isInterrupted, !isUnplugged else { return }
        do {
            try output.activate()
            ownsOutput = true
            if stream.start() { return }
            Self.log.error("The desktop's sound can't play")
        } catch {
            // The desktop goes on without it.
            Self.log.error("The audio session can't play: \(String(describing: error), privacy: .public)")
        }
        // Keep the stream for a route change or media reset, but let other
        // apps play while this desktop is silent.
        releaseOutput()
    }

    private func releaseOutput() {
        guard ownsOutput else { return }
        ownsOutput = false
        output.deactivate()
    }

    private static let log = Logger(subsystem: "org.nerdstorm.daylight.ios", category: "sound")
}

struct SystemSoundOutput: SoundOutput {
    func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
    }

    func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
