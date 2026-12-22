import DaylightDirect
import Testing
@testable import Daylight

/// What the app tells for each way DaylightDirect says that a desktop
/// couldn't be opened, or that it ended (section 4.6).
struct ConnectionOutcomeTests {
    @Test(arguments: [
        (DirectConnectionError.unreachable, ConnectionOutcome.failed(.notFound)),
        (.localNetworkDenied, .localNetworkDenied),
        (.noAnswer, .failed(.noAnswer)),
        (.linkFailed, .failed(.noPath)),
        (.failed, .failed(.noPath)),
        (.cancelled, .cancelled)
    ])
    func tellsWhyNoConnectionWasMade(_ error: DirectConnectionError, _ told: ConnectionOutcome) {
        #expect(ConnectionOutcome(error) == told)
        #expect(ConnectionOutcome(DialFailure.connection(error)) == told)
    }

    @Test(arguments: [
        (LaunchRefusal.unsupportedVersion, ConnectionFailure.incompatible),
        (.blocked, .blocked),
        (.busy, .busy),
        (.invalidRequest, .unsupported),
        (.unavailable, .notFound)
    ])
    func tellsWhyTheMacDeclined(_ refusal: LaunchRefusal, _ told: ConnectionFailure) {
        #expect(ConnectionFailure(refusal) == told)
        #expect(ConnectionOutcome(DialFailure.launch(.refused(refusal))) == .failed(told))
    }

    @Test(arguments: [
        (EndReason.disconnected, ConnectionFailure.noPath),
        (.endedByHost, .noPath),
        (.revoked, .blocked),
        (.hostStopped, .notFound),
        (.mediaFailed, .noPath),
        (.protocolError, .incompatible),
        (.timedOut, .noPath)
    ])
    func tellsWhyADesktopEndedBeforeItsFirstPicture(_ reason: EndReason, _ told: ConnectionFailure) {
        #expect(ConnectionFailure(endedBeforeReady: reason) == told)
        #expect(ConnectionOutcome(DialFailure.launch(.ended(reason))) == .failed(told))
    }

    @Test(arguments: [
        (EndReason.disconnected, SessionEnd.lost),
        (.endedByHost, .endedByHost),
        (.revoked, .revoked),
        (.hostStopped, .hostStopped),
        (.mediaFailed, .lost),
        (.protocolError, .lost),
        (.timedOut, .lost)
    ])
    func tellsWhyAnOpenDesktopEnded(_ reason: EndReason, _ told: SessionEnd) {
        #expect(SessionEnd(reason) == told)
    }

    @Test func everyReasonIsInTheTablesAbove() {
        // The tables name each case once, so none is left to chance.
        #expect(LaunchRefusal.allCases.count == 5 && EndReason.allCases.count == 7)
    }

    @Test func aCancelledLaunchAndAKeyThatCantBeUsedAreTold() {
        #expect(ConnectionOutcome(DialFailure.launch(.cancelled)) == .cancelled)
        #expect(ConnectionOutcome(DialFailure.identity) == .failed(.noPath))
    }

    /// Update Daylight is told only when the Mac refused this device's
    /// version, or one end couldn't read the other.
    @Test func asksForAnUpdateOnlyWhenTheTwoEndsDontUnderstandEachOther() {
        var told: [ConnectionOutcome] = [ConnectionOutcome(DialFailure.identity)]
        told += [DirectConnectionError.unreachable, .localNetworkDenied, .noAnswer, .linkFailed, .failed, .cancelled]
            .map(ConnectionOutcome.init)
        told += LaunchRefusal.allCases.filter { $0 != .unsupportedVersion }
            .map { ConnectionOutcome(LaunchError.refused($0)) }
        told += EndReason.allCases.filter { $0 != .protocolError }.map { ConnectionOutcome(LaunchError.ended($0)) }
        #expect(!told.contains(.failed(.incompatible)))
        #expect(told.count == 17)
    }
}
