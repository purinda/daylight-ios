import AVFoundation
import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// The Mac's picture on the desktop screen, drawn by a real display layer
/// in a window, from pictures a test makes up.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct DesktopPictureViewTests {
    /// The made-up pictures' size: 16 across for each 9 down.
    private static let pictureSize = CGSize(width: 320, height: 180)

    @Test(arguments: [
        // Black above and below, as on an iPhone held upright.
        CGSize(width: 400, height: 300), CGSize(width: 300, height: 400),
        // Black at the sides, as on an iPhone on its side or above a keyboard.
        CGSize(width: 400, height: 150),
        // No black: the space has the picture's shape.
        CGSize(width: 320, height: 180)
    ])
    func drawsThePictureWholeWithBlackAroundIt(space: CGSize) async throws {
        let stage = try Stage(space: space)
        defer { stage.close() }
        let pictures = StandInPictures()
        // The newest picture is there before the view asks for pictures.
        pictures.send(try madeUpPicture(width: 320, height: 180))
        stage.host.pictures = pictures

        try await stage.untilItDraws(.red, at: 0.25, 0.25)
        #expect(stage.wronglyDrawnPoints() == [])
    }

    @Test func keepsThePictureFittedAsItsSpaceChanges() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180))
        stage.host.pictures = pictures
        try await stage.untilItDraws(.red, at: 0.25, 0.25)

        // The keyboard comes up, and then the device turns.
        for space in [CGSize(width: 400, height: 120), CGSize(width: 240, height: 300)] {
            stage.host.frame = CGRect(origin: .zero, size: space)
            try await stage.untilItDraws(.white, at: 0.75, 0.75)
            #expect(stage.wronglyDrawnPoints() == [], "in \(space)")
        }
    }

    @Test func showsEachPictureInPlaceOfTheLast() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let pictures = StandInPictures()
        stage.host.pictures = pictures
        #expect(stage.shade(at: 0.5, 0.5) == .black)

        for shade in [Shade.red, .green, .blue] {
            pictures.send(try madeUpPicture(width: 320, height: 180, shade: shade))
            try await stage.untilItDraws(shade, at: 0.5, 0.5)
        }
    }

    @Test func aDirectStreamPresentsTheNewestPictureOnItsDisplay() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let pictures = Burst()
        stage.host.pictures = pictures
        try await stage.untilItDraws(.green, at: 0.5, 0.5)
        stage.host.pictures = nil
        #expect(stage.shade(at: 0.5, 0.5) == .black)
    }

    @Test func goesOnFromTheNextPictureAfterItsLayerIsFlushed() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .red))
        stage.host.pictures = pictures
        try await stage.untilItDraws(.red, at: 0.5, 0.5)

        let layerView = try #require(stage.host.subviews.first as? PictureLayerView)
        layerView.displayLayer.sampleBufferRenderer.flush(removingPicture: false)
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .green))
        try await stage.untilItDraws(.green, at: 0.5, 0.5)
    }

    @Test func takesThePictureOffAtOnceWhenThereAreNoneToShow() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .red))
        stage.host.pictures = pictures
        try await stage.untilItDraws(.red, at: 0.5, 0.5)
        #expect(pictures.shows == 1 && pictures.stops == 0)

        stage.host.pictures = nil
        // Without waiting for anything: its layer has left the screen.
        #expect(stage.shade(at: 0.5, 0.5) == .black)
        #expect(stage.host.subviews.isEmpty)
        #expect(!pictures.isShowing && pictures.stops == 1)
    }

    @Test func showsPicturesOnlyWhileItIsInAWindow() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .red))

        let apart = PictureHostView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        apart.pictures = pictures
        #expect(!pictures.isShowing && apart.subviews.isEmpty)

        stage.host.pictures = pictures
        try await stage.untilItDraws(.red, at: 0.5, 0.5)
        let container = try #require(stage.host.superview)
        stage.host.removeFromSuperview()
        #expect(!pictures.isShowing && stage.host.subviews.isEmpty)
        #expect(stage.shade(at: 0.5, 0.5) == .black)

        // Back in the window, it shows the newest picture again.
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .green))
        container.addSubview(stage.host)
        #expect(pictures.isShowing && pictures.shows == 2)
        try await stage.untilItDraws(.green, at: 0.5, 0.5)
    }

    @Test func showsNothingOfTheDesktopBeforeWhenGivenAnother() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let first = StandInPictures()
        first.send(try madeUpPicture(width: 320, height: 180, shade: .red))
        stage.host.pictures = first
        try await stage.untilItDraws(.red, at: 0.5, 0.5)
        let firstLayer = try #require(stage.host.subviews.first)

        // The next desktop has no picture yet.
        let second = StandInPictures()
        stage.host.pictures = second
        #expect(!first.isShowing && second.isShowing)
        #expect(stage.shade(at: 0.5, 0.5) == .black)
        #expect(stage.host.subviews.count == 1 && stage.host.subviews.first !== firstLayer)

        // A picture of the first desktop that comes late goes nowhere.
        first.send(try madeUpPicture(width: 320, height: 180, shade: .red))
        second.send(try madeUpPicture(width: 320, height: 180, shade: .blue))
        try await stage.untilItDraws(.blue, at: 0.5, 0.5)

        // Being given the same pictures again changes nothing.
        stage.host.pictures = second
        #expect(second.shows == 1 && second.stops == 0)
    }

    @Test func stopsShowingWhenSwiftUILetsGoOfIt() async throws {
        let stage = try Stage(space: CGSize(width: 400, height: 300))
        defer { stage.close() }
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .red))
        stage.host.pictures = pictures
        try await stage.untilItDraws(.red, at: 0.5, 0.5)

        // Still in its window, as SwiftUI may leave it for a while.
        DesktopPictureView.dismantleUIView(stage.host, coordinator: ())
        #expect(!pictures.isShowing && pictures.stops == 1)
        #expect(stage.shade(at: 0.5, 0.5) == .black)
    }

    @Test func tellsVoiceOverWhoseDesktopItIsAndStopsWhenItGoes() async throws {
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .red))
        let (window, screen) = try window(showing: DesktopPictureView(pictures: pictures, macName: "Studio Mac"),
                                          size: CGSize(width: 400, height: 300))
        defer { window.isHidden = true }

        try await until { pictures.isShowing }
        let host = try #require(screen.view.pictureHost)
        #expect(host.isAccessibilityElement)
        #expect(host.accessibilityLabel == "Desktop of Studio Mac")
        #expect(host.accessibilityTraits.contains(.image))
        try await until { Screenshot(of: window).shade(at: CGPoint(x: 200, y: 150)).isNear(.red) }

        // The desktop closes.
        screen.rootView = AnyView(Color.black)
        try await until { !pictures.isShowing }
        #expect(pictures.shows == 1 && pictures.stops == 1)
        #expect(host.subviews.isEmpty)
    }
}

/// A late duplicate must not replace the most recent direct frame.
private final class Burst: TimedDesktopPictures {
    let frameRate = 120

    func showTimed(_ show: (@Sendable (CVPixelBuffer, PictureStamp) -> Void)?) {
        guard let show else { return }
        do {
            let first = try madeUpPicture(width: 320, height: 180, shade: .red)
            let second = try madeUpPicture(width: 320, height: 180, shade: .green)
            show(first, PictureStamp(number: 1, ticks: 750))
            show(second, PictureStamp(number: 2, ticks: 1_500))
            show(first, PictureStamp(number: 1, ticks: 750))
        } catch {
            Issue.record(error)
        }
    }
}

/// A window with a picture's space at its top left.
@MainActor
private struct Stage {
    let window: UIWindow
    let host = PictureHostView()

    init(space: CGSize) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: space)
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        host.frame = CGRect(origin: .zero, size: space)
        controller.view.addSubview(host)
    }

    func close() {
        host.pictures = nil
        window.isHidden = true
    }

    /// Where a 16-by-9 picture belongs in the space as it is now.
    private var fit: PictureFit {
        PictureFit(picture: CGSize(width: 320, height: 180), in: host.bounds.size)
    }

    /// The colour the window shows at a place in the picture.
    func shade(at x: Double, _ y: Double) -> Shade {
        guard let frame = fit.frame else { return .black }
        return Screenshot(of: window).shade(at: CGPoint(x: frame.minX + frame.width * x,
                                                        y: frame.minY + frame.height * y))
    }

    func untilItDraws(_ shade: Shade, at x: Double, _ y: Double) async throws {
        try await until { self.shade(at: x, y).isNear(shade) }
    }

    /// Each point of the space that doesn't show what `PictureFit` says is
    /// there: black outside a quartered picture, and inside it the quarter
    /// of the picture that the point is over. Points within three points of
    /// an edge between two colours are left out, since those blend.
    func wronglyDrawnPoints() -> [String] {
        guard let frame = fit.frame else { return ["no frame"] }
        let shot = Screenshot(of: window)
        var wrong: [String] = []
        for y in stride(from: 1.5, to: host.bounds.height, by: 7) {
            for x in stride(from: 1.5, to: host.bounds.width, by: 7) {
                let point = CGPoint(x: x, y: y)
                let edges = [frame.minX, frame.midX, frame.maxX].map { abs(x - $0) }
                    + [frame.minY, frame.midY, frame.maxY].map { abs(y - $0) }
                guard edges.allSatisfy({ $0 > 3 }) else { continue }
                let expected = fit.place(at: point).map { place in
                    Shade.quarters[(place.y < 0.5 ? 0 : 2) + (place.x < 0.5 ? 0 : 1)]
                } ?? .black
                let drawn = shot.shade(at: point)
                if !drawn.isNear(expected) { wrong.append("\(drawn) at \(x), \(y), not \(expected)") }
            }
        }
        return wrong
    }
}
