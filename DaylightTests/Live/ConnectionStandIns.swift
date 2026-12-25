import CoreGraphics
import CoreVideo
import DaylightDirect
import DaylightInput
import DaylightPairing
import Foundation
import Network
import os
import Testing
@testable import Daylight

/// A desktop's pictures, which are the ones a test sends, and a pointer
/// that is where a test says. It keeps count of who asked for either.
final class StandInPictures: DesktopPictures {
    private struct State {
        var shows = 0
        var stops = 0
        var show: (@Sendable (CVPixelBuffer) -> Void)?
        var newest: CVPixelBuffer?
        var follows = 0
        var unfollows = 0
        var follow: (@Sendable (ReportedPointer) -> Void)?
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    /// How many times something asked to be shown the pictures.
    var shows: Int { state.withLockUnchecked(\.shows) }
    /// How many times something asked not to be shown them any more.
    var stops: Int { state.withLockUnchecked(\.stops) }
    /// Whether something is being shown the pictures now.
    var isShowing: Bool { state.withLockUnchecked { $0.show != nil } }

    /// How many times something asked where the pointer is.
    var follows: Int { state.withLockUnchecked(\.follows) }
    /// How many times something asked not to be told any more.
    var unfollows: Int { state.withLockUnchecked(\.unfollows) }

    func followPointer(_ take: (@Sendable (ReportedPointer) -> Void)?) {
        state.withLockUnchecked { state in
            if take == nil { state.unfollows += 1 } else { state.follows += 1 }
            state.follow = take
        }
    }

    /// The computer says where its pointer is, to whoever asked.
    func report(_ pointer: ReportedPointer) {
        state.withLockUnchecked(\.follow)?(pointer)
    }

    func show(_ show: (@Sendable (CVPixelBuffer) -> Void)?) {
        let newest = state.withLockUnchecked { state in
            if show == nil { state.stops += 1 } else { state.shows += 1 }
            state.show = show
            return state.newest
        }
        // As the kit does: the newest picture at once, then each later one.
        if let show, let newest { show(newest) }
    }

    /// A picture arrives: it is the newest from now on, and whatever is
    /// being shown the pictures gets it.
    func send(_ pixels: CVPixelBuffer) {
        let show = state.withLockUnchecked { state in
            state.newest = pixels
            return state.show
        }
        show?(pixels)
    }
}

/// A desktop that keeps what it was sent, and counts how often it was
/// stopped. It never contacts a Mac.
final class StandInDesktop: OpenDesktop {
    private struct State {
        var sent: [[InputMessage]] = []
        var stops = 0
    }

    let pictureSize: CGSize
    let takesInput: Bool
    let sound: (any SoundStream)?
    @MainActor private(set) var sharing: StandInChannel?
    @MainActor func openSharing(_ update: @escaping @MainActor @Sendable (SharingUpdate) -> Void) -> any SharingChannel {
        let channel = StandInChannel(update: update)
        sharing = channel
        update(.unreachable)
        return channel
    }

    let shown = StandInPictures()
    var pictures: any DesktopPictures { shown }
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(pictureSize: CGSize, takesInput: Bool, sound: (any SoundStream)? = nil) {
        self.sound = sound
        self.pictureSize = pictureSize
        self.takesInput = takesInput
    }

    /// Each batch of messages sent, in order.
    var sent: [[InputMessage]] { state.withLock(\.sent) }
    /// How many times the desktop was stopped.
    var stops: Int { state.withLock(\.stops) }

    func send(_ input: [InputMessage]) -> Bool {
        state.withLock { $0.sent.append(input) }
        return true
    }

    func stop() {
        state.withLock { $0.stops += 1 }
    }
}

/// Opens desktops as a test says, in place of DaylightDirect. It never
/// contacts a Mac.
@MainActor
final class StandInDialer: DesktopDialing {
    /// What an attempt was asked to open, and where.
    struct Call: Equatable {
        let request: LaunchRequest
        let host: PairedHost
        let address: IPv4Address?
    }

    /// How an attempt ends.
    enum Answer {
        case open
        case fail(DialFailure)
        /// The desktop ends for this reason just as it opens.
        case endAsItOpens(EndReason)
    }

    var answer = Answer.open
    /// Whether the Mac takes this device's pointer and keys.
    var takesInput = true
    var allowsSound = true
    /// Whether an attempt waits until `letGo()`, or until it's given up.
    var holds = false
    /// Whether an attempt that was given up answers all the same, as one
    /// does that had just finished.
    var answersWhenGivenUp = false
    private(set) var calls: [Call] = []
    /// The desktops opened, in order.
    private(set) var desktops: [StandInDesktop] = []
    /// How many attempts were given up while they waited.
    private(set) var givenUp = 0
    private var ended: (@Sendable (EndReason) -> Void)?
    private var arrival: Promise<Void>?
    private var held: Promise<Void>?

    func open(_ request: LaunchRequest, on host: PairedHost, via endpoint: DesktopEndpoint,
              ended: @escaping @Sendable (EndReason) -> Void) async throws(DialFailure) -> any OpenDesktop {
        let address: IPv4Address? = switch endpoint {
        case .local(let ip): ip
        case .internet: nil
        }
        calls.append(Call(request: request, host: host, address: address))
        self.ended = ended
        if holds {
            let held = Promise<Void>()
            self.held = held
            arrival?.fulfil(())
            arrival = nil
            do {
                try await held.value
            } catch {
                givenUp += 1
                if !answersWhenGivenUp { throw DialFailure.connection(.cancelled) }
            }
        }
        switch answer {
        case .open: break
        case .fail(let failure): throw failure
        case .endAsItOpens(let reason): ended(reason)
        }
        // The Mac sends the size it was asked for.
        let desktop = StandInDesktop(pictureSize: CGSize(width: request.width, height: request.height),
                                     takesInput: takesInput,
                                     sound: request.audio && allowsSound ? StandInSound() : nil)
        desktops.append(desktop)
        return desktop
    }

    /// Returns once an attempt waits.
    func untilAnAttemptWaits() async throws {
        guard held == nil else { return }
        let arrival = Promise<Void>()
        self.arrival = arrival
        try await arrival.value
    }

    /// Lets the attempt that waits go on.
    func letGo() {
        held?.fulfil(())
    }

    /// Ends the last desktop asked for, as the Mac or the network would.
    func end(_ reason: EndReason) {
        ended?(reason)
    }
}

/// The 12 seconds an attempt may take, which run out when a test says.
@MainActor
final class StandInDeadline {
    /// How long each wait was asked to be.
    private(set) var asked: [Duration] = []
    /// How many waits were given up before they ran out.
    private(set) var stopped = 0
    private var isUp = false
    private var wait: Promise<Void>?
    private var began: Promise<Void>?
    private var gaveUp: Promise<Void>?

    func pause(_ duration: Duration) async throws {
        asked.append(duration)
        began?.fulfil(())
        began = nil
        guard !isUp else { return }
        let wait = Promise<Void>()
        self.wait = wait
        do {
            try await wait.value
        } catch {
            stopped += 1
            gaveUp?.fulfil(())
            gaveUp = nil
            throw error
        }
    }

    /// The time is up, for a wait that has begun or the next that does.
    func runOut() {
        isUp = true
        wait?.fulfil(())
    }

    /// Returns once a wait has begun.
    func untilItBegins() async throws {
        guard asked.isEmpty else { return }
        let began = Promise<Void>()
        self.began = began
        try await began.value
    }

    /// Returns once a wait has been given up.
    func untilGivenUp() async throws {
        guard stopped == 0 else { return }
        let gaveUp = Promise<Void>()
        self.gaveUp = gaveUp
        try await gaveUp.value
    }
}

/// Returns once everything already due on the main actor has run, such as
/// an ending on its way there from another thread.
@MainActor
func mainActorCatchesUp() async {
    await Task { @MainActor in }.value
}

/// The desktops a test's own task opened. A desktop that nothing holds is
/// ended.
@MainActor
final class KeptSessions {
    var all: [any DesktopSession] = []
}

/// The live connection service on stand-ins, with a made-up Mac: nothing
/// here reaches a network.
@MainActor
struct ConnectionRig {
    static let studioID = UUID(uuidString: "5A3C0E21-7B4D-4F8A-9C61-2D0E8B7F4A13")!
    /// This device's pairing with Studio Mac, which last proved itself at
    /// 192.168.1.20.
    static let pairedStudio = PairedHost(certificate: Data("Studio Mac".utf8), pairID: Data([1]), hostID: studioID,
                                         name: "Studio Mac",
                                         address: HostAddress(host: "studio.local", lastIPv4: "192.168.1.20"))
    /// Studio Mac as Macs lists it once it has proved that it's paired.
    static let studio = NearbyMac(id: MacID(host: studioID), name: "Studio Mac", hostName: "studio.local",
                                  isPaired: true)

    let pairings: StandInPairings
    let dialer = StandInDialer()
    let deadline = StandInDeadline()
    /// Why each desktop ended, as the service reported it.
    let ends = Reports<SessionEnd>()
    let kept = KeptSessions()
    let output = StandInOutput()
    let sound: DesktopSound
    let service: LiveConnectionService

    init(pairings: [PairedHost] = [pairedStudio], account: LiveAccountService? = nil,
         allowsHEVC: Bool = true, playsSound: Bool = true, display: PictureDisplay = .standard) {
        sound = DesktopSound(output: output, center: NotificationCenter())
        self.pairings = StandInPairings(pairings)
        service = LiveConnectionService(store: self.pairings, dialer: dialer, account: account,
                                        sound: sound, playsSound: { playsSound }, allowsHEVC: allowsHEVC,
                                        display: { display }, pause: { [deadline] in try await deadline.pause($0) })
    }

    /// Connects to Studio Mac on this network, or by another route.
    func connect(_ route: ConnectionRoute = .local(studio),
                 picture: PictureSettings = PictureSettings()) async throws -> any DesktopSession {
        try await service.connect(route, picture: picture, ended: ends.report)
    }

    /// Connects to Studio Mac, for what the live session has that
    /// `DesktopSession` doesn't ask of every session.
    func connectLive(picture: PictureSettings = PictureSettings()) async throws -> LiveDesktopSession {
        try #require(try await connect(picture: picture) as? LiveDesktopSession)
    }

    /// Connects to Studio Mac, and holds the desktop that opens.
    func connectAndKeep() async throws {
        kept.all.append(try await connect())
    }
}

/// The channel remains unavailable until the test supplies a grant.
final class StandInChannel: SharingChannel {
    enum Action: Sendable, Equatable {
        case text(String), file(URL), cancel(Int), retry, stop
    }

    let update: @MainActor @Sendable (SharingUpdate) -> Void
    private let recorded = OSAllocatedUnfairLock(initialState: [Action]())
    var actions: [Action] { recorded.withLock { $0 } }

    init(update: @escaping @MainActor @Sendable (SharingUpdate) -> Void) { self.update = update }

    func sendText(_ text: String) { recorded.withLock { $0.append(.text(text)) } }
    func sendFile(at url: URL) { recorded.withLock { $0.append(.file(url)) } }
    func cancel(_ id: Int) { recorded.withLock { $0.append(.cancel(id)) } }
    func retry() {
        recorded.withLock { $0.append(.retry) }
        Task { @MainActor in update(.unreachable) }
    }
    func stop() { recorded.withLock { $0.append(.stop) } }
}
