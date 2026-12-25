import DaylightDirect
import DaylightInput
import DaylightPairing
import Foundation
import Network
import Testing
@testable import Daylight

/// Connecting to a paired Mac with the live connection service, on a
/// stand-in for DaylightDirect. The Mac is made up, and nothing reaches a
/// network. The 12 seconds an attempt may take run out when a test says.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LiveConnectionServiceTests {
    private typealias Rig = ConnectionRig

    // MARK: Finding the Mac

    @Test func opensThePairedMacsDesktopWhereItLastProvedItself() async throws {
        let rig = Rig()
        _ = try await rig.connect()

        let call = try #require(rig.dialer.calls.first)
        #expect(rig.dialer.calls.count == 1 && call.host == Rig.pairedStudio)
        // Not at its name, which anything on the network can answer to.
        #expect(call.address == IPv4Address("192.168.1.20"))
        #expect(call.request == LaunchRequest(PictureSettings(), allowsHEVC: true, playsSound: true))
    }

    @Test func highRefreshChangesOnlyTheLocalRequestRate() async throws {
        let rig = Rig(display: PictureDisplay(maximumFramesPerSecond: 120, lowPower: false, thermalState: .nominal))
        _ = try await rig.connect()
        let request = try #require(rig.dialer.calls.first?.request)
        #expect(request.frameRate == 120)
        #expect(request.startBitrate == 20_000 && request.maximumBitrate == 20_000)
        #expect(request.allowsHEVC && request.audio && request.sharing == .all)

        _ = try await rig.connect(picture: PictureSettings(bitrate: .manual(mbps: 5)))
        let limited = try #require(rig.dialer.calls.last?.request)
        #expect(limited.frameRate == 60)
        #expect(limited.maximumBitrate == 5_000)
    }

    @Test func asksForThePictureChosenForTheMac() async throws {
        let rig = Rig(allowsHEVC: false, playsSound: false)
        let picture = PictureSettings(resolution: .qhd, bitrate: .manual(mbps: 47))
        _ = try await rig.connect(picture: picture)

        let request = try #require(rig.dialer.calls.first?.request)
        #expect(request.width == 2560 && request.height == 1440 && request.frameRate == 60)
        #expect(request.startBitrate == 47_000 && request.maximumBitrate == 47_000)
        #expect(!request.allowsHEVC && !request.audio && request.sharing == .all)
    }

    @Test func aMacThatHasntProvedThatItsPairedIsntFound() async throws {
        let rig = Rig()
        var claimed = Rig.studio
        claimed.isPaired = false
        await #expect(throws: ConnectionFailure.notFound) { _ = try await rig.connect(.local(claimed)) }
        #expect(rig.dialer.calls.isEmpty)
    }

    @Test(arguments: [nil, "studio.local", "192.168.1.300", "", "fe80::1"])
    func aMacWithNoAddressItProvedItselfFromIsntFound(_ lastIPv4: String?) async throws {
        let studio = Rig.pairedStudio
        let moved = PairedHost(certificate: studio.certificate, pairID: studio.pairID, hostID: studio.hostID,
                               name: studio.name, address: HostAddress(host: "studio.local", lastIPv4: lastIPv4))
        let rig = Rig(pairings: [moved])
        await #expect(throws: ConnectionFailure.notFound) { _ = try await rig.connect() }
        #expect(rig.dialer.calls.isEmpty)
    }

    @Test func aMacThisDeviceIsntPairedWithIsntFound() async throws {
        let unpaired = Rig(pairings: [])
        await #expect(throws: ConnectionFailure.notFound) { _ = try await unpaired.connect() }
        #expect(unpaired.dialer.calls.isEmpty)

        let rig = Rig()
        let unknown = NearbyMac(id: MacID("not-a-host-id"), name: "Studio Mac", hostName: "studio.local",
                                isPaired: true)
        await #expect(throws: ConnectionFailure.notFound) { _ = try await rig.connect(.local(unknown)) }
        #expect(rig.dialer.calls.isEmpty)
    }

    @Test func aSignedOutDeviceNeverAttemptsInternetRendezvous() async throws {
        let rig = Rig()
        let onAccount = AccountMac(id: Rig.studio.id, name: "Studio Mac", isOnline: true)
        await #expect(throws: ConnectionFailure.noPath) { _ = try await rig.connect(.internet(onAccount)) }
        #expect(rig.dialer.calls.isEmpty)
    }

    @Test func aBitrateTheMacWontTakeIsUnsupported() async throws {
        let rig = Rig()
        let picture = PictureSettings(bitrate: .manual(mbps: 400))
        await #expect(throws: ConnectionFailure.unsupported) { _ = try await rig.connect(picture: picture) }
        #expect(rig.dialer.calls.isEmpty)
    }

    // MARK: A desktop that doesn't open

    @Test(arguments: [
        (DialFailure.connection(.unreachable), ConnectionFailure.notFound),
        (.connection(.noAnswer), .noAnswer),
        (.connection(.linkFailed), .noPath),
        (.identity, .noPath),
        (.launch(.refused(.busy)), .busy),
        (.launch(.refused(.blocked)), .blocked),
        (.launch(.refused(.invalidRequest)), .unsupported),
        (.launch(.refused(.unsupportedVersion)), .incompatible),
        (.launch(.ended(.timedOut)), .noPath)
    ])
    func tellsWhyTheDesktopCouldntBeOpened(_ failure: DialFailure, _ told: ConnectionFailure) async throws {
        let rig = Rig()
        rig.dialer.answer = .fail(failure)
        await #expect(throws: told) { _ = try await rig.connect() }
        try await rig.deadline.untilGivenUp()
        #expect(rig.deadline.stopped == 1 && rig.ends.count == 0)
    }

    @Test func localNetworkBeingOffIsntAConnectionFailure() async throws {
        let rig = Rig()
        rig.dialer.answer = .fail(.connection(.localNetworkDenied))
        await #expect(throws: LocalNetworkDenied()) { _ = try await rig.connect() }
    }

    @Test func aDesktopThatEndsAsItOpensWasNeverOpen() async throws {
        let rig = Rig()
        rig.dialer.answer = .endAsItOpens(.hostStopped)
        await #expect(throws: ConnectionFailure.notFound) { _ = try await rig.connect() }

        // It's closed, and nothing says that a desktop ended.
        #expect(rig.dialer.desktops.map(\.stops) == [1] && rig.ends.count == 0)
        await rig.sound.untilIdle()
        #expect(rig.output.log.isEmpty)
        rig.dialer.end(.timedOut)
        await mainActorCatchesUp()
        #expect(rig.ends.count == 0)
    }

    // MARK: Twelve seconds, and giving up

    @Test func givesUpAfterTwelveSeconds() async throws {
        let rig = Rig()
        rig.dialer.holds = true
        let connecting = Task { _ = try await rig.connect() }
        try await rig.dialer.untilAnAttemptWaits()
        try await rig.deadline.untilItBegins()
        #expect(rig.deadline.asked == [.seconds(12)])
        rig.deadline.runOut()

        await #expect(throws: ConnectionFailure.noPath) { try await connecting.value }
        // The attempt was told to give up, and nothing was opened.
        #expect(rig.dialer.givenUp == 1 && rig.dialer.desktops.isEmpty)
    }

    @Test func aDesktopThatOpensJustAsTheTimeRunsOutIsOpen() async throws {
        let rig = Rig()
        rig.dialer.holds = true
        rig.dialer.answersWhenGivenUp = true
        let connecting = Task { try await rig.connectAndKeep() }
        try await rig.dialer.untilAnAttemptWaits()
        rig.deadline.runOut()

        try await connecting.value
        #expect(rig.dialer.givenUp == 1 && rig.dialer.desktops.map(\.stops) == [0])
    }

    @Test func aDesktopThatOpensInTimeStopsTheClock() async throws {
        let rig = Rig()
        let session = try await rig.connect()
        try await rig.deadline.untilGivenUp()
        #expect(rig.deadline.asked == [.seconds(12)] && rig.deadline.stopped == 1)

        // The time running out afterwards changes nothing.
        rig.deadline.runOut()
        await mainActorCatchesUp()
        #expect(rig.dialer.desktops.map(\.stops) == [0] && rig.ends.count == 0)
        session.disconnect()
    }

    /// What the Mac said as the time ran out is told, as it says more than
    /// that the time ran out.
    @Test func aRefusalThatComesAsTheTimeRunsOutIsTold() async throws {
        let rig = Rig()
        rig.dialer.holds = true
        rig.dialer.answersWhenGivenUp = true
        rig.dialer.answer = .fail(.launch(.refused(.busy)))
        let connecting = Task { _ = try await rig.connect() }
        try await rig.dialer.untilAnAttemptWaits()
        rig.deadline.runOut()
        await #expect(throws: ConnectionFailure.busy) { try await connecting.value }
    }

    @Test func cancellingGivesUpTheAttempt() async throws {
        let rig = Rig()
        rig.dialer.holds = true
        let connecting = Task { _ = try await rig.connect() }
        try await rig.dialer.untilAnAttemptWaits()
        connecting.cancel()

        await #expect(throws: CancellationError.self) { try await connecting.value }
        try await rig.deadline.untilGivenUp()
        #expect(rig.dialer.givenUp == 1 && rig.dialer.desktops.isEmpty && rig.deadline.stopped == 1)
    }

    @Test func aDesktopThatOpensAsThePersonCancelsIsClosed() async throws {
        let rig = Rig()
        rig.dialer.holds = true
        rig.dialer.answersWhenGivenUp = true
        let connecting = Task { _ = try await rig.connect() }
        try await rig.dialer.untilAnAttemptWaits()
        connecting.cancel()

        await #expect(throws: CancellationError.self) { try await connecting.value }
        #expect(rig.dialer.desktops.map(\.stops) == [1])
        await rig.sound.untilIdle()
        #expect(rig.output.log.isEmpty)
    }

    @Test func aFailureAfterThePersonCancelsSaysNothing() async throws {
        let rig = Rig()
        rig.dialer.holds = true
        rig.dialer.answersWhenGivenUp = true
        rig.dialer.answer = .fail(.launch(.refused(.busy)))
        let connecting = Task { _ = try await rig.connect() }
        try await rig.dialer.untilAnAttemptWaits()
        connecting.cancel()
        await #expect(throws: CancellationError.self) { try await connecting.value }
    }

    // MARK: Sound

    @Test(arguments: [(false, true), (true, false), (false, false)])
    func leavesOtherAudioAloneWhenEitherSideDisablesSound(_ enabled: Bool, _ allowed: Bool) async throws {
        let rig = Rig(playsSound: enabled)
        rig.dialer.allowsSound = allowed
        let session = try await rig.connect()
        #expect(rig.dialer.calls.first?.request.audio == enabled)
        session.disconnect()
        await rig.sound.untilIdle()
        #expect(rig.output.log.isEmpty)
    }

    @Test func keepsTheDesktopOpenWhenAudioIsUnavailable() async throws {
        let rig = Rig()
        rig.output.fails = true
        let session = try await rig.connect()
        let desktop = try #require(rig.dialer.desktops.first)
        let stream = try #require(desktop.sound as? StandInSound)
        await rig.sound.untilIdle()
        #expect(stream.log.isEmpty)
        session.send(.text("a"))
        #expect(desktop.sent.count == 1 && desktop.stops == 0 && rig.ends.count == 0)
        session.disconnect()
    }

    // MARK: An open desktop

    @Test(arguments: [(EndReason.endedByHost, SessionEnd.endedByHost), (.revoked, .revoked),
                      (.hostStopped, .hostStopped), (.timedOut, .lost), (.mediaFailed, .lost)])
    func tellsOnceWhyAnOpenDesktopEnded(_ reason: EndReason, _ told: SessionEnd) async throws {
        let rig = Rig()
        let session = try await rig.connect()
        #expect(rig.ends.count == 0)
        rig.dialer.end(reason)
        #expect(try await rig.ends.next() == told)
        await rig.sound.untilIdle()
        #expect(rig.output.log == ["activate", "deactivate"])
        let sound = try #require(rig.dialer.desktops.first?.sound as? StandInSound)
        #expect(sound.log == ["start", "stop"])

        // Whatever comes after the first ending changes nothing, and
        // nothing more goes to the Mac.
        rig.dialer.end(.disconnected)
        session.send(.text("a"))
        await mainActorCatchesUp()
        #expect(rig.ends.count == 1 && rig.dialer.desktops.first?.sent.isEmpty == true)
    }

    @Test func aDesktopNobodyHoldsAnyMoreIsEnded() async throws {
        let rig = Rig()
        do {
            let session = try await rig.connect()
            withExtendedLifetime(session) {
                #expect(rig.dialer.desktops.map(\.stops) == [0])
            }
        }
        #expect(rig.dialer.desktops.map(\.stops) == [1])
        await rig.sound.untilIdle()
        #expect(rig.output.log == ["activate", "deactivate"])
        rig.dialer.end(.disconnected)
        await mainActorCatchesUp()
        #expect(rig.ends.count == 0)
    }

    @Test func disconnectingEndsTheDesktopAndReportsNothing() async throws {
        let rig = Rig()
        let session = try await rig.connect()
        let stream = try #require(rig.dialer.desktops.first?.sound as? StandInSound)
        await rig.sound.untilIdle()
        #expect(stream.log == ["start"])
        session.disconnect()
        await rig.sound.untilIdle()
        #expect(stream.log == ["start", "stop"] && rig.output.log == ["activate", "deactivate"])
        #expect(rig.dialer.desktops.map(\.stops) == [1])

        rig.dialer.end(.disconnected)
        session.send(.text("a"))
        session.disconnect()
        await mainActorCatchesUp()
        #expect(rig.ends.count == 0)
        #expect(rig.dialer.desktops.map(\.stops) == [1] && rig.dialer.desktops.first?.sent.isEmpty == true)
    }

    @Test func sendsWhatTheKeyboardTypedAndPressed() async throws {
        let rig = Rig()
        let session = try await rig.connect()
        session.send(.text("Hello"))
        session.send(.key(.character("c"), .command))
        session.send(.key(.escape, []))
        // Nothing is sent for what the Mac can't take.
        session.send(.text("a\u{7}b"))

        let desktop = try #require(rig.dialer.desktops.first)
        #expect(desktop.sent == [try InputMessage.text("Hello"),
                                 try InputMessage.press(keyFor: "c", modifiers: .command),
                                 try InputMessage.press(0x29)])
    }

    @Test func sendsWhatThePointerDoes() async throws {
        let rig = Rig()
        let session = try await rig.connectLive(picture: PictureSettings(resolution: .hd))
        session.send(.place(x: 0.5, y: 1))
        session.send(.button(.primary, pressed: true))
        session.send(.button(.primary, pressed: false))
        // Half a point waits for the other half.
        session.send(.move(right: 0.5, down: 0))
        session.send(.move(right: 0.5, down: 0))
        // Nothing goes to a desktop that has ended.
        session.disconnect()
        session.send(.move(right: 5, down: 5))

        let desktop = try #require(rig.dialer.desktops.first)
        #expect(desktop.sent == [[try InputMessage.pointerPosition(x: 640, y: 719, width: 1280, height: 720)],
                                 [.button(.left, pressed: true)], [.button(.left, pressed: false)],
                                 [try InputMessage.pointerMovement(dx: 1, dy: 0)]])
    }

    /// The desktop shows the pictures the Mac sends, at the size the Mac
    /// says they are, and knows whether the Mac takes its input.
    @Test(arguments: [true, false])
    func hasTheDesktopsPicturesAndWhetherTheMacTakesInput(_ takesInput: Bool) async throws {
        let rig = Rig()
        rig.dialer.takesInput = takesInput
        let session = try await rig.connectLive(picture: PictureSettings(resolution: .qhd))
        let desktop = try #require(rig.dialer.desktops.first)
        #expect(session.pictureSize == CGSize(width: 2560, height: 1440) && session.takesInput == takesInput)
        #expect(session.pictures === desktop.shown)

        // The newest picture stays once the desktop has ended.
        session.disconnect()
        #expect(session.pictures === desktop.shown)
    }

    @Test func unreachableSharingCanRetryWithoutSendingInput() async throws {
        let rig = Rig()
        let session = try await rig.connect()
        let updates = Reports<SharingUpdate>()
        session.startSharing(updates.report)
        #expect(try await updates.next() == .unreachable)
        session.retrySharing()
        #expect(try await updates.next() == .unreachable)

        session.pasteToMac("text")
        session.sendFile(at: URL(fileURLWithPath: "/dev/null"))
        session.disconnect()
        session.retrySharing()
        #expect(updates.count == 2 && rig.dialer.desktops.first?.sent.isEmpty == true)
    }
}
