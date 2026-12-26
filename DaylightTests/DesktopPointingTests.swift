import CoreGraphics
import DaylightMedia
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
        #expect(pointing.pointer?.viewport.frame == nil)
        pointing.show(picture: picture, in: space, mode: mode)
        #expect(pointing.pointer?.viewport.frame == CGRect(x: 0, y: 0, width: 800, height: 400))
        // The device turns, and the mode changes.
        pointing.show(picture: picture, in: CGSize(width: 400, height: 800), mode: mode)
        #expect(pointing.pointer?.viewport.frame == CGRect(x: 0, y: 300, width: 400, height: 200))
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
            + [.move(right: 10, down: 0), .move(right: 30, down: 10), .scroll(right: 0, down: 30)])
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
        #expect(pointing.pointer?.viewport.frame == nil)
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
        #expect(pointing.pointer?.viewport.frame == CGRect(x: 0, y: 75, width: 800, height: 450))
        #expect(pointing.pointer?.placement == .unknown)
    }

    /// Two fingers that part about (300, 200) until the picture is twice as
    /// large.
    private func pinch(_ pointing: DesktopPointing) {
        pointing.touchesBegan([(1, point(250, 200)), (2, point(350, 200))], time: 0)
        pointing.touchesMoved([1: point(240, 200), 2: point(360, 200)], time: 0.1)
        pointing.touchesMoved([1: point(180, 200), 2: point(420, 200)], time: 0.2)
        pointing.touchesEnded([1, 2], time: 0.3)
    }

    @Test func switchingToADifferentDisplayFitsItWithoutMovingThePointer() {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        pinch(pointing)
        #expect(pointing.magnification != .none)
        pointing.resetViewport()
        #expect(pointing.magnification == .none)
        #expect(pointing.pointer?.mode == .touch)
        #expect(sent.inputs.isEmpty)
    }

    @Test func aPinchInTouchModeMagnifiesThePictureAndSendsNothing() {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        #expect(pointing.magnification == .none)
        pinch(pointing)
        // What was under the fingers, 100 points left of the middle, stays
        // there while everything else grows away from it.
        #expect(pointing.magnification == DesktopMagnification(scale: 2, offset: CGSize(width: 100, height: 0)))
        #expect(pointing.pointer?.viewport.frame == CGRect(x: -300, y: -200, width: 1600, height: 800))
        #expect(sent.inputs.isEmpty)
        // A tap clicks what now shows under it.
        pointing.touchesBegan([(3, point(500, 200))], time: 2)
        pointing.touchesEnded([3], time: 2.1)
        #expect(sent.inputs == [Self.middle] + Self.click)

        // Pinched back, the desktop is whole.
        pointing.touchesBegan([(4, point(200, 200)), (5, point(600, 200))], time: 3)
        pointing.touchesMoved([4: point(220, 200), 5: point(580, 200)], time: 3.1)
        pointing.touchesMoved([4: point(380, 200), 5: point(420, 200)], time: 3.2)
        pointing.touchesEnded([4, 5], time: 3.3)
        #expect(pointing.magnification == .none)
    }

    /// The computer doesn't say where its pointer is.
    @Test func aPinchInTrackpadModeLeavesThePictureWhole() {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .trackpad)
        pointing.follow(StandInPictures())
        pinch(pointing)
        #expect(pointing.magnification == .none)
        #expect(sent.inputs.isEmpty)
    }

    private nonisolated static func shown(_ x: Double, _ y: Double) -> ReportedPointer { .shown(PicturePlace(x: x, y: y)) }

    @Test func aPinchedPictureFollowsThePointerInTrackpadMode() async throws {
        let pointing = makePointing()
        let pictures = StandInPictures()
        pointing.follow(pictures)
        #expect(pictures.follows == 1)
        // The first place may come before the desktop knows its size.
        pictures.report(Self.shown(0.5, 0.5))
        try await until { pointing.reported != nil }
        pointing.show(picture: picture, in: space, mode: .trackpad)
        #expect(pointing.magnification == .none)
        pinch(pointing)
        #expect(pointing.magnification == DesktopMagnification(scale: 2, offset: .zero))

        pictures.report(Self.shown(1, 1))
        try await until { pointing.magnification.offset != .zero }
        #expect(pointing.magnification == DesktopMagnification(scale: 2, offset: CGSize(width: -400, height: -200)))
        pictures.report(.elsewhere)
        try await until { pointing.reported == .elsewhere }
        #expect(pointing.magnification.offset == CGSize(width: -400, height: -200))
        #expect(sent.inputs.isEmpty)
        // Drawing the desktop again asks nothing again.
        pointing.follow(pictures)
        #expect(pictures.follows == 1 && pictures.unfollows == 0)
    }

    @Test func nothingIsKeptOfThePointerOfADesktopThatClosed() async throws {
        let pointing = makePointing()
        let first = StandInPictures(), second = StandInPictures()
        pointing.show(picture: picture, in: space, mode: .trackpad)
        pointing.follow(first)
        first.report(Self.shown(0.5, 0.5))
        try await until { pointing.reported != nil }
        // Another is on its way as the desktop closes.
        first.report(Self.shown(1, 1))
        pointing.close()
        #expect(first.unfollows == 1)
        #expect(pointing.reported == nil)
        pointing.close()
        #expect(first.unfollows == 1)

        // The next desktop's Mac doesn't say, so there's no pinch.
        pointing.show(picture: picture, in: space, mode: .trackpad)
        pointing.follow(second)
        for _ in 0..<20 { await Task.yield() }
        #expect(pointing.reported == nil)
        pinch(pointing)
        #expect(pointing.magnification == .none)
    }

    /// Places that come while the main actor is busy: only the last counts,
    /// and whoever gave them didn't wait.
    @Test func onlyTheNewestPlaceWaits() async throws {
        var taken: [ReportedPointer] = []
        let newest = NewestPointer { taken.append($0) }
        for place in 0...100 { newest.came(Self.shown(Double(place) / 100, 0)) }
        newest.came(.elsewhere)
        #expect(taken == [])
        try await until { !taken.isEmpty }
        #expect(taken == [.elsewhere])
        // From another thread, as the kit gives them.
        await Task.detached { newest.came(Self.shown(0, 1)) }.value
        try await until { taken.count == 2 }
        #expect(taken == [.elsewhere, Self.shown(0, 1)])
        for _ in 0..<20 { await Task.yield() }
        #expect(taken.count == 2)
    }

    /// As the kit's come from the Mac.
    @Test func readsThePlaceThatTheKitGives() {
        #expect(ReportedPointer(PointerPlace.shown(x: 0.25, y: 1)) == Self.shown(0.25, 1))
        #expect(ReportedPointer(PointerPlace.elsewhere) == .elsewhere)
    }

    @Test func thePictureIsWholeAgainInTrackpadModeAndOnceTheDesktopCloses() {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        pinch(pointing)
        #expect(pointing.magnification.scale == 2)
        pointing.show(picture: picture, in: space, mode: .trackpad)
        #expect(pointing.magnification == .none)

        pointing.show(picture: picture, in: space, mode: .touch)
        #expect(pointing.magnification == .none)
        pinch(pointing)
        // A sheet over the desktop leaves the view as it is.
        pointing.letGo()
        #expect(pointing.magnification.scale == 2)
        pointing.close()
        #expect(pointing.magnification == .none)
    }

    @Test func aPinchedPictureKeepsItsZoomWhenTheSpaceChanges() {
        let pointing = makePointing()
        pointing.show(picture: picture, in: space, mode: .touch)
        pinch(pointing)
        pointing.show(picture: picture, in: CGSize(width: 400, height: 800), mode: .touch)
        #expect(pointing.magnification.scale == 2)
        #expect(pointing.pointer?.viewport.magnification == pointing.magnification)
    }
}
