import DaylightInput
import DaylightMedia
import Foundation
import Testing
import UIKit
import os
@testable import Daylight

@MainActor
struct LocalCursorTests {
    private let picture = CGSize(width: 1600, height: 800)

    private func report(_ ack: UInt32, x: Double = 0.5, visible: Bool = true,
                        shape: CursorShape = .arrow, width: Int = 1600) -> DesktopCursor {
        DesktopCursor(place: .shown(x: x, y: 0.5), shape: shape, visible: visible,
                      acknowledgedInputs: ack, displayWidth: width, displayHeight: 800)
    }

    @Test func onlyReplaysLaterMovementOverAuthoritativePosition() {
        let cursor = LocalCursor(picture: picture)
        cursor.accepted(1, motion: .relative(8, 0))
        #expect(cursor.place == nil)
        cursor.received(report(0))
        cursor.accepted(3) // Keyboard batch
        cursor.accepted(1, motion: .relative(16, 0))
        let moved = ReportedPointer.shown(PicturePlace(x: 824.0 / 1600, y: 0.5))
        #expect(cursor.place == moved)
        cursor.received(report(1, x: 808.0 / 1600))
        #expect(cursor.place == moved)
        cursor.received(report(4, x: 808.0 / 1600))
        #expect(cursor.place == moved)
        cursor.received(report(5, x: 0.8, shape: .iBeam))
        cursor.received(report(4))
        cursor.received(report(6))
        #expect(cursor.place == .shown(PicturePlace(x: 0.8, y: 0.5)))
        #expect(cursor.shape == .iBeam)
    }

    @Test func aFastStrokeStaysSmoothWithDelayedAndCoalescedReports() {
        let cursor = LocalCursor(picture: picture)
        cursor.received(report(0))
        // 120 samples per second, with reports arriving up to 12 samples
        // late. Include the actual quantisation of the wire coordinate.
        for sample in 1...240 {
            cursor.accepted(1, motion: .relative(1, 0))
            if sample.isMultiple(of: 2) {
                let ack = max(0, sample - (sample.isMultiple(of: 10) ? 12 : 6))
                let x = ((800 + Double(ack)) / 1600 * 65535).rounded() / 65535
                cursor.received(report(UInt32(ack), x: x))
            }
            guard case .shown(let place) = cursor.place else {
                Issue.record("Missing pointer mid-stroke")
                return
            }
            #expect(abs(place.x * 1600 - Double(800 + sample)) < 0.01)
        }
    }

    @Test func preservesFractionalHotSpotsUntilMotionIsApplied() {
        let cursor = LocalCursor(picture: picture)
        cursor.received(report(0, x: 645.55 / 1600))
        #expect(cursor.place == .shown(PicturePlace(x: 645.55 / 1600, y: 0.5)))
        cursor.accepted(1, motion: .relative(1, 0))
        #expect(cursor.place == .shown(PicturePlace(x: 647.0 / 1600, y: 0.5)))
    }

    @Test func handlesRolloverAndResumesAfterAStall() {
        let cursor = LocalCursor(picture: picture)
        cursor.accepted(Int(UInt32.max))
        cursor.received(report(UInt32.max))
        cursor.accepted(1, motion: .relative(4, 0))
        cursor.received(report(0, x: 0.6))
        cursor.received(report(UInt32.max))
        #expect(cursor.place == .shown(PicturePlace(x: 0.6, y: 0.5)))
        for _ in 1...600 { cursor.accepted(1, motion: .relative(1, 0)) }
        cursor.received(report(12))
        #expect(cursor.place == .shown(PicturePlace(x: 1560.0 / 1600, y: 0.5)))
        cursor.received(report(600))
        #expect(cursor.place == .shown(PicturePlace(x: 0.5, y: 0.5)))
    }

    @Test func letterboxAndDraggingUseHostBounds() {
        let cursor = LocalCursor(picture: picture)
        cursor.received(report(0, width: 800))
        cursor.accepted(1, motion: .absolute(0, 0))
        #expect(cursor.place == .shown(PicturePlace(x: 0.5, y: 0.5)))
        cursor.accepted(1, motion: .button(.primary, true))
        cursor.accepted(1, motion: .absolute(0, 0))
        cursor.received(report(2, width: 800))
        #expect(cursor.place == .shown(PicturePlace(x: 0.25, y: 0)))
        cursor.accepted(1, motion: .relative(2000, 2000))
        #expect(cursor.place == .shown(PicturePlace(x: 1199.0 / 1600, y: 799.0 / 800)))
        cursor.received(report(4, visible: false))
        #expect(cursor.shape == nil)
        cursor.received(DesktopCursor(place: .elsewhere, shape: .arrow, visible: false,
                                      acknowledgedInputs: 4, displayWidth: 800, displayHeight: 800))
        #expect(cursor.place == .elsewhere)
        #expect(cursor.shape == nil)
    }

    @Test func everyGlyphHasAnImageAndAnAlignedHotSpot() throws {
        let view = DesktopCursorView()
        for shape in CursorShape.allCases {
            let place = CGPoint(x: 203, y: 144)
            view.show(shape, at: place)
            #expect(!view.isHidden && !view.isUserInteractionEnabled)
            #expect(view.shape == shape)
            #expect(view.bounds.contains(view.hotSpot))
            #expect(view.frame.origin.x + view.hotSpot.x == place.x)
            #expect(view.frame.origin.y + view.hotSpot.y == place.y)
            #expect(view.image?.cgImage != nil)
        }
    }

    @Test func movesAfterTheGuardWithoutAnotherVideoFrameAndHidesOnClose() async throws {
        let direct = DirectPictures()
        let desktop = CursorDesktop(pictures: direct)
        let session = LiveDesktopSession(desktop, sound: DesktopSound()) { _ in }
        defer { session.disconnect() }
        let pointing = DesktopPointing()
        pointing.send = { session.send($0) }
        let surface = TouchSurfaceView(frame: CGRect(x: 0, y: 0, width: 800, height: 400), takesMouse: false)
        surface.picture = picture
        surface.pointing = pointing
        surface.show()
        let view = surface.cursorView
        pointing.follow(direct)
        #expect(view.isHidden)
        direct.send(report(0))
        try await until { !view.isHidden }
        let start = view.frame.origin.x
        pointing.touchesBegan([(1, CGPoint(x: 100, y: 100))], time: 1)
        pointing.touchesMoved([1: CGPoint(x: 109, y: 100)], time: 2)
        #expect(view.frame.origin.x == start)
        pointing.touchesMoved([1: CGPoint(x: 119, y: 100)], time: 3)
        #expect(view.frame.origin.x == start + 4.5)
        pointing.touchesEnded([1], time: 4)
        direct.send(report(1, shape: .crosshair))
        try await until { view.shape == .crosshair }
        #expect(view.frame.midX == 404.5)
        direct.send(report(2, x: 809.0 / 1600))
        try await until { view.shape == .arrow }
        #expect(view.frame.origin.x == start + 4.5)
        if let folder = ProcessInfo.processInfo.environment["DAYLIGHT_RENDER_DIR"] {
            let png = UIGraphicsImageRenderer(size: surface.bounds.size).pngData { context in
                UIImage(resource: .alpineDawn).draw(in: surface.bounds)
                surface.layer.render(in: context.cgContext)
            }
            try png.write(to: URL(filePath: folder).appending(path: "desktop-pointer.png"))
        }
        pointing.follow(StandInPictures())
        #expect(view.isHidden)
        direct.send(report(2))
        pointing.close()
        #expect(view.isHidden)
    }

    @Test func predictionFollowsSuccessfulWholeMessagesOnly() {
        let direct = DirectPictures()
        let desktop = CursorDesktop(pictures: direct)
        let session = LiveDesktopSession(desktop, sound: DesktopSound()) { _ in }
        defer { session.disconnect() }
        let cursor = direct.cursor
        cursor.received(report(0))
        session.send(.move(right: 0.75, down: 0))
        #expect(cursor.place == .shown(PicturePlace(x: 0.5, y: 0.5)))
        session.send(.move(right: 0.75, down: 0))
        session.send(.key(.returnKey, []))
        #expect(cursor.place == .shown(PicturePlace(x: 801.0 / 1600, y: 0.5)))
        desktop.writable.withLock { $0 = false }
        session.send(.move(right: 15, down: 0))
        #expect(cursor.place == .shown(PicturePlace(x: 801.0 / 1600, y: 0.5)))
        cursor.received(report(3, x: 0.75))
        #expect(cursor.place == .shown(PicturePlace(x: 0.75, y: 0.5)))
    }
}

private final class DirectPictures: CursorPictures {
    let cursor = LocalCursor(picture: CGSize(width: 1600, height: 800))
    private let take = OSAllocatedUnfairLock<(@Sendable (DesktopCursor) -> Void)?>(initialState: nil)
    func followCursor(_ take: (@Sendable (DesktopCursor) -> Void)?) { self.take.withLock { $0 = take } }
    func send(_ report: DesktopCursor) { take.withLock { $0 }?(report) }
    func show(_ show: (@Sendable (CVPixelBuffer) -> Void)?) {}
}

private final class CursorDesktop: OpenDesktop {
    let pictures: any DesktopPictures
    let writable = OSAllocatedUnfairLock(initialState: true)
    let pictureSize = CGSize(width: 1600, height: 800)
    let takesInput = true
    var sound: (any SoundStream)? { nil }
    init(pictures: any DesktopPictures) { self.pictures = pictures }
    func send(_ input: [InputMessage]) -> Bool { writable.withLock { $0 } }
    func stop() {}
    @MainActor func openSharing(_ update: @escaping @MainActor @Sendable (SharingUpdate) -> Void) -> any SharingChannel {
        StandInChannel(update: update)
    }
}
