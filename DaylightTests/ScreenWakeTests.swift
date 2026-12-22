import Testing
@testable import Daylight

/// The screen stays on while a desktop is open, and may dim and lock again
/// on every way out of one.
@MainActor
struct ScreenWakeTests {
    private let studio = SampleMacs.studio

    /// A way out of an open desktop.
    enum WayOut: CaseIterable, Sendable {
        case disconnect, endedByHost, revoked, hostStopped, lost, background

        @MainActor
        func take(_ harness: Harness) {
            switch self {
            case .disconnect: harness.model.disconnect()
            case .endedByHost: harness.connections.session?.end(.endedByHost)
            case .revoked: harness.connections.session?.end(.revoked)
            case .hostStopped: harness.connections.session?.end(.hostStopped)
            case .lost: harness.connections.session?.end(.lost)
            case .background: harness.model.movedToBackground()
            }
        }
    }

    private func openDesktop() async -> Harness {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        return harness
    }

    @Test func staysOnOnceADesktopIsOpenAndNotBefore() async {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        #expect(!harness.screen.staysAwake)
        harness.model.connect(to: studio.id)
        #expect(harness.model.connection == .connecting(.studio))
        #expect(!harness.screen.staysAwake)
        await harness.model.connectTask?.value
        #expect(harness.screen.staysAwake)
        #expect(harness.screen.changes == [true])
    }

    @Test(arguments: WayOut.allCases)
    func mayLockAgainOnEveryWayOut(_ wayOut: WayOut) async {
        let harness = await openDesktop()
        #expect(harness.screen.staysAwake)
        wayOut.take(harness)
        #expect(!harness.screen.staysAwake)
        // And stays so while the alert that says why is up, and after it.
        harness.model.becameActive()
        harness.model.dismissAlert()
        #expect(harness.screen.changes == [true, false])
    }

    @Test func staysOnAgainForTheNextDesktop() async {
        let harness = await openDesktop()
        harness.connections.session?.end(.lost)
        harness.model.retryAfterAlert()
        #expect(!harness.screen.staysAwake)
        await harness.model.connectTask?.value
        #expect(harness.screen.staysAwake)
        #expect(harness.screen.changes == [true, false, true])
    }

    @Test func neverStaysOnForADesktopThatDoesNotOpen() async {
        let failing = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio],
                              connectionOutcome: .fail(.noAnswer))
        failing.model.becameActive()
        failing.model.connect(to: studio.id)
        await failing.model.connectTask?.value
        #expect(failing.screen.changes == [])

        let waiting = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio], connectionOutcome: .wait)
        waiting.model.becameActive()
        waiting.model.connect(to: studio.id)
        waiting.model.cancelConnecting()
        #expect(waiting.screen.changes == [])
    }
}
