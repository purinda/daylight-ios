import CoreGraphics
import Testing
@testable import Daylight

/// Connecting, and what Macs says when a connection fails or a session ends
/// (A7, A15, sections 4.3 and 4.6).
@MainActor
struct ConnectionTests {
    private let studio = SampleMacs.studio
    private let air = SampleMacs.air

    @Test func connectsLocallyToAMacOnThisNetworkEvenWhenItIsOnTheAccount() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(studio)]))
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        #expect(harness.model.connection == .connecting(.studio))
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .connected(.studio))
        #expect(harness.connections.routes == [.local(studio.proved)])
    }

    @Test func connectsOverTheInternetToAnAccountMacThatIsNotHere() async {
        let harness = Harness(pairs: [SampleMacs.pairedAir], signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(air)]))
        harness.model.becameActive()
        harness.model.connect(to: air.id)
        #expect(harness.model.connection == .connecting(.airOnAccount))
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .connected(.airOnAccount))
        #expect(harness.connections.routes == [.internet(SampleMacs.onAccount(air))])
    }

    @Test func explainsAPairedMacThatCannotBeReached() {
        let signedOut = Harness(pairs: [SampleMacs.pairedAir])
        signedOut.model.becameActive()
        signedOut.model.connect(to: air.id)
        #expect(signedOut.model.alert == ConnectionAlert(mac: .airOnAccount, reason: .failed(.notFound), device: .iPhone))
        #expect(signedOut.model.connection == .idle)
        #expect(signedOut.connections.routes.isEmpty)

        let offline = Harness(pairs: [SampleMacs.pairedAir], signedIn: true,
                              accountMacs: .macs([SampleMacs.onAccount(air, online: false)]))
        offline.model.becameActive()
        offline.model.connect(to: air.id)
        #expect(offline.model.alert == ConnectionAlert(mac: .airOnAccount, reason: .failed(.notOnline), device: .iPhone))
        #expect(offline.connections.routes.isEmpty)
    }

    @Test func sendsTheKeyboardToTheOpenDesktopOnly() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        harness.model.send(.text("early"))
        await harness.model.connectTask?.value
        let session = harness.connections.session

        harness.model.send(.text("a"))
        harness.model.send(.key(.character("c"), .command))
        harness.model.disconnect()
        harness.model.send(.text("late"))
        #expect(session?.inputs == [.text("a"), .key(.character("c"), .command)])
    }

    @Test func sendsThePointerToTheOpenDesktopOnly() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        harness.model.send(.move(right: 1, down: 1))
        await harness.model.connectTask?.value
        let session = harness.connections.session

        harness.model.send(.place(x: 0.5, y: 0.5))
        harness.model.send(.button(.primary, pressed: true))
        harness.model.send(.button(.primary, pressed: false))
        session?.end(.endedByHost)
        harness.model.send(.scroll(right: 0, down: 4))
        #expect(session?.pointerInputs == [.place(x: 0.5, y: 0.5), .button(.primary, pressed: true),
                                           .button(.primary, pressed: false)])
    }

    @Test func theDesktopShowsItsSessionsPictureUntilItCloses() async {
        var picture = PictureSettings()
        picture.resolution = .qhd
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio],
                              pictureSettings: [studio.id: picture])
        harness.model.becameActive()
        #expect(harness.model.desktop == nil)
        harness.model.connect(to: studio.id)
        #expect(harness.model.desktop == nil)
        await harness.model.connectTask?.value
        #expect(harness.model.desktop?.pictureSize == CGSize(width: 2560, height: 1440))
        #expect(harness.model.desktop?.takesInput == true)
        #expect(harness.model.desktop?.pictures == nil)

        // The last picture stays behind the alert that says why it ended.
        harness.connections.session?.end(.endedByHost)
        #expect(harness.model.desktop?.pictureSize == CGSize(width: 2560, height: 1440))
        // Reconnect makes way for the next desktop's.
        harness.model.retryAfterAlert()
        #expect(harness.model.desktop == nil)
        await harness.model.connectTask?.value
        #expect(harness.model.desktop != nil)

        harness.connections.session?.end(.hostStopped)
        harness.model.dismissAlert()
        #expect(harness.model.desktop == nil)
    }

    @Test func theDesktopsPictureGoesWhenItIsDisconnectedOrLeftBehind() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        harness.model.disconnect()
        #expect(harness.model.desktop == nil)

        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        harness.model.movedToBackground()
        // It stays behind the alert that offers Reconnect.
        #expect(harness.model.desktop != nil)
        harness.model.becameActive()
        harness.model.dismissAlert()
        #expect(harness.model.desktop == nil)
    }

    @Test func connectsOnlyToPairedMacs() {
        let harness = Harness(nearby: .found([studio]))
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        #expect(harness.model.connection == .idle)
        #expect(harness.model.alert == nil)
        #expect(harness.connections.routes.isEmpty)
    }

    /// Its pairing works on this network only, whatever the account lists.
    @Test func neverConnectsToSunshineOverTheInternet() async {
        let onAccount = AccountMac(id: SampleMacs.linuxID, name: "Linux PC", isOnline: true)
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedLinux], signedIn: true,
                              accountMacs: .macs([onAccount]))
        harness.model.becameActive()
        harness.model.connect(to: SampleMacs.linuxID)
        #expect(harness.connections.routes.isEmpty)
        let linux = MacSummary(id: SampleMacs.linuxID, name: "Linux PC", kind: .sunshine)
        #expect(harness.model.alert == ConnectionAlert(mac: linux, reason: .failed(.notFound), device: .iPhone))
    }

    @Test(arguments: [ConnectionFailure.notFound, .noAnswer, .notOnline, .busy, .blocked, .incompatible, .unsupported,
                      .noPath, .otherAppRunning, .desktopDidNotStart, .notPaired])
    func showsWhyAConnectionFailed(_ failure: ConnectionFailure) async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio],
                              connectionOutcome: .fail(failure))
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .idle)
        #expect(harness.model.alert == ConnectionAlert(mac: .studio, reason: .failed(failure), device: .iPhone))
    }

    /// Nothing is wrong with the Mac, so no alert names it: Macs says that
    /// Local Network is off, and how to turn it on.
    @Test func showsLocalNetworkInsteadOfAnAlertWhenConnectingIsDeniedIt() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio],
                              connectionOutcome: .localNetworkDenied)
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        #expect(harness.model.connection == .connecting(.studio))
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .idle)
        #expect(harness.model.alert == nil)
        #expect(harness.model.macs.network == .localNetworkOff)
        #expect(harness.model.connectTask == nil)
    }

    @Test func tryAgainConnectsAgainAndOKDismisses() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio],
                              connectionOutcome: .fail(.noPath))
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(harness.model.alert?.retry == .tryAgain)

        harness.connections.outcome = .connect
        harness.model.retryAfterAlert()
        #expect(harness.model.alert == nil)
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .connected(.studio))
        #expect(harness.connections.routes.count == 2)

        harness.model.disconnect()
        harness.connections.outcome = .fail(.busy)
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(harness.model.alert?.retry == nil)
        harness.model.retryAfterAlert()
        #expect(harness.connections.routes.count == 3)
        harness.model.dismissAlert()
        #expect(harness.model.alert == nil)
    }

    /// A Mac that doesn't answer stays listed, and trying again asks it
    /// again. Once it's no longer found, the alert says to check that it's
    /// hosting instead.
    @Test func aMacThatDoesNotAnswerIsNotFoundOnceItIsGone() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio],
                              connectionOutcome: .fail(.noAnswer))
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(harness.model.alert?.reason == .failed(.noAnswer))
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        harness.model.retryAfterAlert()
        await harness.model.connectTask?.value
        #expect(harness.connections.routes.count == 2)
        #expect(harness.model.alert?.reason == .failed(.noAnswer))

        harness.discovery.report(.found([]))
        harness.model.retryAfterAlert()
        #expect(harness.model.alert?.reason == .failed(.notFound))
        #expect(harness.connections.routes.count == 2)
    }

    @Test func cancelStopsConnectingWithoutAnAlert() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], connectionOutcome: .wait)
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        let attempt = harness.model.connectTask
        harness.model.cancelConnecting()
        #expect(harness.model.connection == .idle)
        await attempt?.value
        #expect(attempt?.isCancelled == true)
        #expect(harness.model.connection == .idle)
        #expect(harness.model.alert == nil)
    }

    @Test func opensOneDesktopAtATime() async {
        let harness = Harness(nearby: .found([studio, air]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        harness.model.connect(to: air.id)
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .connected(.studio))
        harness.model.connect(to: air.id)
        #expect(harness.connections.routes == [.local(studio.proved)])
    }

    @Test func aSessionThatEndsSaysWhyAndCanReconnect() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value

        // The desktop stays behind the alert, as on the Ended board.
        harness.connections.session?.end(.endedByHost)
        #expect(harness.model.connection == .ended(.studio))
        #expect(harness.model.alert == ConnectionAlert(mac: .studio, reason: .ended(.endedByHost), device: .iPhone))
        #expect(harness.model.alert?.retry == .reconnect)

        harness.model.retryAfterAlert()
        #expect(harness.model.connection == .connecting(.studio))
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .connected(.studio))

        harness.connections.session?.end(.revoked)
        #expect(harness.model.alert?.retry == nil)
        harness.model.dismissAlert()
        #expect(harness.model.connection == .idle)
        #expect(harness.model.alert == nil)
    }

    @Test func disconnectEndsTheSessionQuietly() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        let session = harness.connections.session

        harness.model.disconnect()
        #expect(session?.isOpen == false)
        #expect(harness.model.connection == .idle)
        #expect(harness.model.alert == nil)
    }

    @Test func movingToTheBackgroundEndsTheDesktop() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        let session = harness.connections.session

        harness.model.movedToBackground()
        #expect(session?.isOpen == false)
        #expect(harness.model.connection == .ended(.studio))
        #expect(harness.model.alert == ConnectionAlert(mac: .studio, reason: .ended(.background), device: .iPhone))
        #expect(harness.model.alert?.retry == .reconnect)
    }

    @Test func movingToTheBackgroundWhileConnectingCancelsQuietly() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], connectionOutcome: .wait)
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        let attempt = harness.model.connectTask
        harness.model.movedToBackground()
        await attempt?.value
        #expect(harness.model.connection == .idle)
        #expect(harness.model.alert == nil)
    }
}
