import CoreGraphics
import Foundation
import Testing
@testable import Daylight

/// The touches on the open desktop: what reaches the Mac, and the wait for
/// a finger that stays where it is. Every wait here ends when the test is
/// cancelled, so the time limit fails a lost wake-up rather than stalling
/// the run.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DesktopPointingTests {
    /// What was sent to the Mac, in order.
    private final class Sent {
        var inputs: [PointerInput] = []
    }

    /// The time, as touches tell it.
    private final class Clock {
        var now: TimeInterval = 0
    }

    private let sleeps = Sleeps()
    private let sent = Sent()
    private let clock = Clock()
    private let picture = CGSize(width: 1600, height: 800)
    private let space = CGSize(width: 800, height: 400)

    private static let middle = PointerInput.place(x: 0.5, y: 0.5)
    private static let click: [PointerInput] = [.button(.primary, pressed: true), .button(.primary, pressed: false)]

    private func makePointing() -> DesktopPointing {
        let pointing = DesktopPointing(now: { [clock] in clock.now }, sleep: { [sleeps] in try await sleeps.sleep($0) })
        pointing.send = { [sent] in sent.inputs.append($0) }
        return pointing
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) * 1e-18
    }

    /// Waits for a wait to end, cancelling it if the test is cancelled
    /// meanwhile.
    private func finish(_ task: Task<Void, Never>?) async {
        guard let task else { return }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// Nothing on the Mac moves until someone touches the screen.
    @Test(arguments: PointerMode.allCases)
    func showingADesktopSendsNothing(_ mode: PointerMode) {
        let pointing = makePointing()
        #expect(pointing.frame == nil)
        pointing.show(picture: picture, in: space, mode: mode)
        #expect(pointing.frame == CGRect(x: 0, y: 0, width: 800, height: 400))
        // The device turns, and the mode changes.
        pointing.show(picture: picture, in: CGSize(width: 400, height: 800), mode: mode)
        #expect(pointing.frame == CGRect(x: 0, y: 300, width: 400, height: 200))
        pointing.show(picture: picture, in: space, mode: mode == .trackpad ? .touch : .trackpad)
        pointing.letGo()
        #expect(sent.inputs.isEmpty)
        #expect(pointing.timer == nil)
        #expect(pointing.pointer?.placement == .unknown)
    }

    @Test func aTapInTrackpadModeClicksOnTheMac() {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .trackpad)
        pointing.touchesBegan([(1, point(100, 100))], time: 1)
        pointing.touchesEnded([1], time: 1.1)
        #expect(sent.inputs == [Self.middle] + Self.click)
        // One finger then moves the pointer, and two scroll.
        pointing.touchesBegan([(2, point(100, 100))], time: 5)
        pointing.touchesMoved([2: point(120, 100)], time: 6)
        pointing.touchesMoved([2: point(150, 110)], time: 7)
        pointing.touchesEnded([2], time: 8)
        pointing.touchesBegan([(3, point(300, 100)), (4, point(300, 180))], time: 9)
        pointing.touchesMoved([3: point(300, 120), 4: point(300, 200)], time: 9.1)
        pointing.touchesMoved([3: point(300, 150), 4: point(300, 230)], time: 9.2)
        pointing.touchesEnded([3, 4], time: 9.3)
        #expect(sent.inputs == [Self.middle] + Self.click
            + [.move(right: 30, down: 10), .scroll(right: 0, down: 30)])
    }

    @Test func aTapInTouchModeClicksWhereItLands() {
        let pointing = makePointing()
        // The picture is 800 by 400, with 100 of black above and below.
        pointing.show(picture: picture, in: CGSize(width: 800, height: 600), mode: .touch)
        pointing.touchesBegan([(1, point(200, 200))], time: 1)
        pointing.touchesEnded([1], time: 1.1)
        #expect(sent.inputs == [.place(x: 0.25, y: 0.25)] + Self.click)
        pointing.touchesBegan([(2, point(200, 50))], time: 2)
        pointing.touchesEnded([2], time: 2.1)
        #expect(sent.inputs.count == 3)
    }

    @Test func aTouchThatHoldsPressesWhenItsTimeComes() async throws {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        clock.now = 10.02
        pointing.touchesBegan([(1, point(200, 100))], time: 10)
        try await sleeps.waitUntilStarted(1)
        // Half a second from when the finger came down, not from now.
        #expect(abs(seconds(sleeps.durations[0]) - 0.48) < 1e-6)
        #expect(sent.inputs.isEmpty)

        // The wait was long enough, even if the clock says a little less.
        clock.now = 10.49
        let timer = pointing.timer
        sleeps.endAll()
        await finish(timer)
        #expect(sent.inputs == [.place(x: 0.25, y: 0.25), .button(.primary, pressed: true)])
        #expect(pointing.timer == nil)

        pointing.touchesMoved([1: point(400, 200)], time: 11)
        pointing.touchesEnded([1], time: 12)
        #expect(sent.inputs == [.place(x: 0.25, y: 0.25), .button(.primary, pressed: true), Self.middle,
                                .button(.primary, pressed: false)])
    }

    @Test func aFingerThatLiftsFirstIsNotPressedLater() async throws {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        pointing.touchesBegan([(1, point(200, 100))], time: 0)
        try await sleeps.waitUntilStarted(1)
        let timer = pointing.timer
        pointing.touchesEnded([1], time: 0.1)
        #expect(pointing.timer == nil)
        // The wait ends with its task, and adds nothing.
        await finish(timer)
        sleeps.endAll()
        #expect(sent.inputs == [.place(x: 0.25, y: 0.25)] + Self.click)
    }

    @Test func aDoubleTapAndHoldWaitsOnlyForWhatIsLeft() async throws {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .trackpad)
        pointing.touchesBegan([(1, point(100, 100))], time: 1)
        pointing.touchesEnded([1], time: 1.1)
        clock.now = 1.25
        pointing.touchesBegan([(2, point(100, 100))], time: 1.2)
        try await sleeps.waitUntilStarted(1)
        #expect(abs(seconds(sleeps.durations[0]) - 0.1) < 1e-6)
        clock.now = 1.36
        let timer = pointing.timer
        sleeps.endAll()
        await finish(timer)
        #expect(sent.inputs == [Self.middle] + Self.click + [.button(.primary, pressed: true)])
        pointing.touchesEnded([2], time: 2)
        #expect(sent.inputs.last == .button(.primary, pressed: false))
    }

    /// A drag under way in Touch mode: the button is down on the Mac.
    private func dragging() async throws -> DesktopPointing {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        pointing.touchesBegan([(1, point(200, 100))], time: 0)
        try await sleeps.waitUntilStarted(1)
        let timer = pointing.timer
        sleeps.endAll()
        await finish(timer)
        #expect(sent.inputs == [.place(x: 0.25, y: 0.25), .button(.primary, pressed: true)])
        sent.inputs = []
        return pointing
    }

    /// A sheet opens, or the app leaves the front.
    @Test func lettingGoReleasesWhatIsHeld() async throws {
        let pointing = try await dragging()
        pointing.letGo()
        #expect(sent.inputs == [.button(.primary, pressed: false)])
        pointing.letGo()
        // The finger that is still down does nothing more.
        pointing.touchesMoved([1: point(600, 300)], time: 2)
        pointing.touchesEnded([1], time: 3)
        #expect(sent.inputs == [.button(.primary, pressed: false)])
    }

    @Test func touchesTheSystemTakesAwayReleaseWhatIsHeld() async throws {
        let pointing = try await dragging()
        pointing.touchesCancelled()
        pointing.touchesCancelled()
        #expect(sent.inputs == [.button(.primary, pressed: false)])
    }

    @Test func changingThePointerModeReleasesWhatIsHeld() async throws {
        let pointing = try await dragging()
        pointing.show(picture: picture, in: space, mode: .trackpad)
        #expect(sent.inputs == [.button(.primary, pressed: false)])
        #expect(pointing.pointer?.mode == .trackpad)
    }

    @Test func closingReleasesWhatIsHeldAndKeepsNothingOfTheDesktop() async throws {
        let pointing = try await dragging()
        pointing.close()
        #expect(sent.inputs == [.button(.primary, pressed: false)])
        #expect(pointing.frame == nil)
        #expect(pointing.pointer == nil)
        #expect(pointing.timer == nil)
        // Touches with no desktop do nothing.
        pointing.touchesBegan([(2, point(100, 100))], time: 5)
        pointing.touchesMoved([2: point(300, 100)], time: 5.5)
        pointing.touchesEnded([2], time: 6)
        pointing.touchesCancelled()
        pointing.letGo()
        #expect(sent.inputs == [.button(.primary, pressed: false)])

        // The next desktop starts from the middle again.
        pointing.show(picture: picture, in: space, mode: .trackpad)
        pointing.touchesBegan([(3, point(100, 100))], time: 7)
        pointing.touchesEnded([3], time: 7.1)
        #expect(sent.inputs == [.button(.primary, pressed: false), Self.middle] + Self.click)
    }

    @Test func aPictureOfAnotherSizeIsAnotherDesktop() async throws {
        let pointing = try await dragging()
        pointing.show(picture: CGSize(width: 1920, height: 1080), in: CGSize(width: 800, height: 600), mode: .touch)
        #expect(sent.inputs == [.button(.primary, pressed: false)])
        #expect(pointing.frame == CGRect(x: 0, y: 75, width: 800, height: 450))
        #expect(pointing.pointer?.placement == .unknown)
    }

    /// The screen can't yet draw a pinched picture.
    @Test func aPinchLeavesThePictureWhole() {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        pointing.touchesBegan([(1, point(300, 200)), (2, point(400, 200))], time: 0)
        pointing.touchesMoved([1: point(280, 200), 2: point(420, 200)], time: 0.1)
        pointing.touchesMoved([1: point(100, 200), 2: point(700, 200)], time: 0.2)
        pointing.touchesEnded([1, 2], time: 0.3)
        #expect(pointing.frame == CGRect(x: 0, y: 0, width: 800, height: 400))
        #expect(sent.inputs.isEmpty)
    }
}
