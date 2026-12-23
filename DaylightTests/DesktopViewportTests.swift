import CoreGraphics
import Testing
@testable import Daylight

/// Where the Mac's picture is, whole and pinched, at iPhone and iPad sizes.
struct DesktopViewportTests {
    private let picture = CGSize(width: 1920, height: 1080)

    private func expectNear(_ value: CGFloat?, _ expected: CGFloat, _ comment: Comment? = nil,
                            sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(value.map { abs($0 - expected) < 0.001 } ?? false, comment, sourceLocation: sourceLocation)
    }

    private func expectNear(_ frame: CGRect?, _ expected: CGRect, sourceLocation: SourceLocation = #_sourceLocation) {
        expectNear(frame?.minX, expected.minX, "x", sourceLocation: sourceLocation)
        expectNear(frame?.minY, expected.minY, "y", sourceLocation: sourceLocation)
        expectNear(frame?.width, expected.width, "width", sourceLocation: sourceLocation)
        expectNear(frame?.height, expected.height, "height", sourceLocation: sourceLocation)
    }

    /// The spaces a desktop is shown in: iPhone in landscape, iPad both
    /// ways, and iPad windows that are narrow, wide and short.
    static let spaces: [CGSize] = [CGSize(width: 874, height: 402), CGSize(width: 1210, height: 834),
                                   CGSize(width: 834, height: 1210), CGSize(width: 320, height: 834),
                                   CGSize(width: 507, height: 834), CGSize(width: 1210, height: 300),
                                   CGSize(width: 694, height: 1210), CGSize(width: 874, height: 120)]

    @Test(arguments: spaces)
    func showsThePictureWholeInTheMiddleAndNeverStretched(_ space: CGSize) throws {
        let frame = try #require(DesktopViewport(picture: picture, in: space).frame)
        // Its shape is the picture's.
        expectNear(frame.width / frame.height, 16.0 / 9)
        // It touches two facing edges of the space, and goes past none.
        #expect(abs(frame.width - space.width) < 0.001 || abs(frame.height - space.height) < 0.001)
        #expect(frame.width <= space.width + 0.001 && frame.height <= space.height + 0.001)
        // What is left over is the same on either side.
        expectNear(frame.midX, space.width / 2)
        expectNear(frame.midY, space.height / 2)
    }

    @Test func fitsAWidePictureInATallSpaceAndATallOneInAWideSpace() {
        expectNear(DesktopViewport(picture: picture, in: CGSize(width: 874, height: 402)).frame,
                   CGRect(x: (874 - 402 * 16.0 / 9) / 2, y: 0, width: 402 * 16.0 / 9, height: 402))
        expectNear(DesktopViewport(picture: picture, in: CGSize(width: 834, height: 1210)).frame,
                   CGRect(x: 0, y: (1210 - 834 * 9.0 / 16) / 2, width: 834, height: 834 * 9.0 / 16))
        expectNear(DesktopViewport(picture: CGSize(width: 1080, height: 1920), in: CGSize(width: 800, height: 400)).frame,
                   CGRect(x: 287.5, y: 0, width: 225, height: 400))
    }

    @Test func hasNoFrameWithoutASize() {
        for (picture, space) in [(CGSize.zero, CGSize(width: 800, height: 450)), (picture, CGSize.zero),
                                 (picture, CGSize(width: 800, height: 0)),
                                 (CGSize(width: CGFloat.infinity, height: 9), CGSize(width: 800, height: 450)),
                                 (CGSize(width: -16, height: 9), CGSize(width: 800, height: 450))] {
            var viewport = DesktopViewport(picture: picture, in: space)
            #expect(viewport.frame == nil)
            #expect(viewport.place(at: CGPoint(x: 10, y: 10)) == nil)
            #expect(viewport.nearestPlace(to: CGPoint(x: 10, y: 10)) == nil)
            #expect(viewport.point(of: PicturePlace(x: 0.5, y: 0.5)) == nil)
            // And nothing done to it gives it one.
            viewport.pinch(by: 2, about: CGPoint(x: 10, y: 10))
            viewport.bringIntoSight(PicturePlace(x: 1, y: 1), margin: 40)
            #expect(viewport.frame == nil)
            #expect(viewport.zoom == 1)
        }
    }

    @Test func tellsThePlaceUnderAPointAndThePointOfAPlace() throws {
        // The picture is 800 by 450, with 75 of black above and below.
        let viewport = DesktopViewport(picture: picture, in: CGSize(width: 800, height: 600))
        #expect(viewport.place(at: CGPoint(x: 400, y: 300)) == PicturePlace(x: 0.5, y: 0.5))
        #expect(viewport.place(at: CGPoint(x: 0, y: 75)) == PicturePlace(x: 0, y: 0))
        #expect(viewport.place(at: CGPoint(x: 800, y: 525)) == PicturePlace(x: 1, y: 1))
        #expect(viewport.place(at: CGPoint(x: 200, y: 187.5)) == PicturePlace(x: 0.25, y: 0.25))
        // Black is no place.
        #expect(viewport.place(at: CGPoint(x: 400, y: 74)) == nil)
        #expect(viewport.place(at: CGPoint(x: 400, y: 526)) == nil)
        #expect(viewport.place(at: CGPoint(x: -1, y: 300)) == nil)
        #expect(viewport.place(at: CGPoint(x: CGFloat.nan, y: 300)) == nil)
        // The nearest place to it is on the picture's edge.
        #expect(viewport.nearestPlace(to: CGPoint(x: 400, y: 10)) == PicturePlace(x: 0.5, y: 0))
        #expect(viewport.nearestPlace(to: CGPoint(x: 900, y: 700)) == PicturePlace(x: 1, y: 1))
        #expect(viewport.nearestPlace(to: CGPoint(x: 200, y: 187.5)) == PicturePlace(x: 0.25, y: 0.25))
        #expect(viewport.nearestPlace(to: CGPoint(x: CGFloat.infinity, y: 10)) == nil)
        #expect(viewport.point(of: PicturePlace(x: 0.25, y: 0.25)) == CGPoint(x: 200, y: 187.5))
        #expect(viewport.point(of: PicturePlace(x: 1, y: 1)) == CGPoint(x: 800, y: 525))
    }

    @Test func tellsWhichOfThePictureShows() {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 800, height: 600))
        expectNear(viewport.visible, CGRect(x: 0, y: 75, width: 800, height: 450))
        #expect(viewport.shows(at: CGPoint(x: 0, y: 75)))
        #expect(viewport.shows(at: CGPoint(x: 800, y: 525)))
        #expect(!viewport.shows(at: CGPoint(x: 400, y: 74)))
        #expect(!viewport.shows(at: CGPoint(x: 801, y: 300)))
        #expect(!viewport.shows(at: CGPoint(x: CGFloat.nan, y: 300)))
        #expect(viewport.nearestVisiblePlace(to: CGPoint(x: 900, y: 700)) == PicturePlace(x: 1, y: 1))
        #expect(viewport.nearestVisiblePlace(to: CGPoint(x: CGFloat.infinity, y: 10)) == nil)

        // Twice as large, half of it is out of sight each way across and
        // some of it down.
        viewport.pinch(by: 2, about: CGPoint(x: 400, y: 300))
        expectNear(viewport.visible, CGRect(x: 0, y: 0, width: 800, height: 600))
        #expect(viewport.shows(at: CGPoint(x: 400, y: 10)))
        #expect(!viewport.shows(at: CGPoint(x: 801, y: 300)))
        #expect(viewport.nearestVisiblePlace(to: CGPoint(x: 1000, y: 300)) == PicturePlace(x: 0.75, y: 0.5))
        #expect(DesktopViewport(picture: picture, in: .zero).visible == nil)
        #expect(!DesktopViewport(picture: picture, in: .zero).shows(at: .zero))
    }

    /// The picture view draws the picture where `PictureFit` says, so while
    /// the desktop is whole the two must agree to the last bit.
    @Test(arguments: spaces)
    func agreesWithThePictureViewWhileTheDesktopIsWhole(_ space: CGSize) {
        let viewport = DesktopViewport(picture: picture, in: space)
        let fit = PictureFit(picture: picture, in: space)
        #expect(viewport.frame == fit.frame)
        for across in stride(from: -10.0, through: space.width + 10, by: space.width / 16) {
            for down in stride(from: -10.0, through: space.height + 10, by: space.height / 16) {
                let point = CGPoint(x: across, y: down)
                #expect(viewport.place(at: point) == fit.place(at: point))
            }
        }
    }

    @Test func aPinchEnlargesThePictureAboutWhatIsUnderIt() throws {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 800, height: 450))
        let anchor = CGPoint(x: 200, y: 100)
        let under = try #require(viewport.place(at: anchor))
        viewport.pinch(by: 2, about: anchor)
        #expect(viewport.zoom == 2)
        #expect(!viewport.showsAll)
        expectNear(viewport.frame, CGRect(x: -200, y: -100, width: 1600, height: 900))
        // The same place is still under the fingers.
        let after = try #require(viewport.place(at: anchor))
        expectNear(after.x, under.x)
        expectNear(after.y, under.y)
    }

    @Test func aPinchStopsAtFourTimesAndAtTheWholeDesktop() {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 800, height: 450))
        viewport.pinch(by: 3, about: CGPoint(x: 400, y: 225))
        viewport.pinch(by: 3, about: CGPoint(x: 400, y: 225))
        #expect(viewport.zoom == 4)
        expectNear(viewport.frame, CGRect(x: -1200, y: -675, width: 3200, height: 1800))
        // Pinching back shows the whole desktop, in the middle again,
        // wherever the fingers are.
        viewport.pinch(by: 0.1, about: CGPoint(x: 700, y: 400))
        #expect(viewport.zoom == 1)
        #expect(viewport.showsAll)
        expectNear(viewport.frame, CGRect(x: 0, y: 0, width: 800, height: 450))
        // A pinch that isn't one changes nothing.
        for scale in [0, -1, CGFloat.nan, CGFloat.infinity] {
            viewport.pinch(by: scale, about: CGPoint(x: 400, y: 225))
            #expect(viewport.zoom == 1)
        }
    }

    @Test func aPinchThatMovesCarriesThePictureWithIt() throws {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 800, height: 450))
        viewport.pinch(by: 2, about: CGPoint(x: 400, y: 225))
        let under = try #require(viewport.place(at: CGPoint(x: 400, y: 225)))
        viewport.pinch(by: 1, about: CGPoint(x: 400, y: 225), shift: CGVector(dx: -100, dy: 50))
        let moved = try #require(viewport.place(at: CGPoint(x: 300, y: 275)))
        expectNear(moved.x, under.x)
        expectNear(moved.y, under.y)
        // It stops when the picture's edge reaches the edge of the space.
        viewport.pinch(by: 1, about: CGPoint(x: 400, y: 225), shift: CGVector(dx: 5000, dy: 5000))
        expectNear(viewport.frame, CGRect(x: 0, y: 0, width: 1600, height: 900))
        viewport.pinch(by: 1, about: CGPoint(x: 400, y: 225), shift: CGVector(dx: -5000, dy: -5000))
        expectNear(viewport.frame, CGRect(x: -800, y: -450, width: 1600, height: 900))
    }

    /// The screen draws the picture whole and then enlarges it about the
    /// middle of the space and moves it. That must put it at `frame`.
    @Test(arguments: spaces)
    func theMagnificationPutsThePictureWhereThePinchHasIt(_ space: CGSize) throws {
        var viewport = DesktopViewport(picture: picture, in: space)
        #expect(viewport.magnification == .none)
        let whole = try #require(viewport.frame)
        for (scale, across, down) in [(1.1, 0.3, 0.6), (1.7, 0.9, 0.2), (0.8, 0.5, 0.5), (3, 0.1, 0.9)] {
            viewport.pinch(by: scale, about: CGPoint(x: space.width * across, y: space.height * down),
                           shift: CGVector(dx: 30, dy: -20))
            let magnification = viewport.magnification
            #expect(magnification.scale == viewport.zoom)
            let drawn = CGRect(x: space.width / 2 + (whole.minX - space.width / 2) * magnification.scale
                                + magnification.offset.width,
                               y: space.height / 2 + (whole.minY - space.height / 2) * magnification.scale
                                + magnification.offset.height,
                               width: whole.width * magnification.scale, height: whole.height * magnification.scale)
            expectNear(viewport.frame, drawn)
        }
        // Whole again, however it is asked for.
        viewport.showAll()
        #expect(viewport.showsAll)
        #expect(viewport.magnification == .none)
        #expect(viewport == DesktopViewport(picture: picture, in: space))
        #expect(DesktopViewport(picture: picture, in: .zero).magnification == .none)
    }

    /// On iPhone the picture is narrower than the screen, so a small pinch
    /// leaves it in the middle from side to side.
    @Test func staysInTheMiddleAlongASideItDoesNotFill() {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 1000, height: 450))
        viewport.pinch(by: 1.2, about: CGPoint(x: 150, y: 400), shift: CGVector(dx: 300, dy: 0))
        // 960 wide, which is still less than 1000.
        expectNear(viewport.frame?.width, 960)
        expectNear(viewport.frame?.midX, 500)
        // It fills the height, and so moves that way: what was under the
        // fingers still is.
        expectNear(viewport.frame?.height, 540)
        expectNear(viewport.frame?.minY, -80)
    }

    @Test func followsAPlaceByTheLeastThatBringsItIntoSight() throws {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 800, height: 450))
        // The whole desktop never moves.
        viewport.bringIntoSight(PicturePlace(x: 1, y: 1), margin: 40)
        expectNear(viewport.frame, CGRect(x: 0, y: 0, width: 800, height: 450))

        viewport.pinch(by: 2, about: CGPoint(x: 400, y: 225))
        let before = try #require(viewport.frame)
        // In sight already: nothing moves.
        viewport.bringIntoSight(PicturePlace(x: 0.5, y: 0.5), margin: 40)
        viewport.bringIntoSight(PicturePlace(x: 0.3, y: 0.7), margin: 40)
        #expect(viewport.frame == before)
        // Off to the right and below: it comes to 40 points from those edges.
        viewport.bringIntoSight(PicturePlace(x: 0.9, y: 0.8), margin: 40)
        let point = try #require(viewport.point(of: PicturePlace(x: 0.9, y: 0.8)))
        expectNear(point.x, 760)
        expectNear(point.y, 410)
        // A corner of the desktop comes as near the margin as the picture's
        // edge allows.
        viewport.bringIntoSight(PicturePlace(x: 0, y: 0), margin: 40)
        expectNear(viewport.frame, CGRect(x: 0, y: 0, width: 1600, height: 900))
    }

    @Test func aMarginWiderThanTheSpaceBringsThePlaceToTheMiddle() throws {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 800, height: 450))
        viewport.pinch(by: 4, about: CGPoint(x: 400, y: 225))
        viewport.bringIntoSight(PicturePlace(x: 0.25, y: 0.75), margin: 10_000)
        let point = try #require(viewport.point(of: PicturePlace(x: 0.25, y: 0.75)))
        expectNear(point.x, 400)
        expectNear(point.y, 225)
    }

    /// The device turns, the window is resized or the keyboard comes up.
    @Test func keepsItsMiddleAndItsZoomWhenTheSpaceChanges() throws {
        var viewport = DesktopViewport(picture: picture, in: CGSize(width: 1210, height: 834))
        viewport.pinch(by: 3, about: CGPoint(x: 705, y: 417))
        let middle = try #require(viewport.place(at: CGPoint(x: 605, y: 417)))
        #expect(middle != PicturePlace(x: 0.5, y: 0.5))
        // An iPad turns: the same place is in the middle.
        viewport.resize(to: CGSize(width: 834, height: 1210))
        #expect(viewport.zoom == 3)
        let turned = try #require(viewport.place(at: CGPoint(x: 417, y: 605)))
        expectNear(turned.x, middle.x)
        expectNear(turned.y, middle.y)

        for space in Self.spaces {
            viewport.resize(to: space)
            #expect(viewport.zoom == 3)
            let frame = try #require(viewport.frame)
            expectNear(frame.width / frame.height, 16.0 / 9)
            // Nothing shows beside the picture that it could cover, and it
            // is in the middle along a side that it doesn't fill.
            #expect(frame.width <= space.width + 0.001 ? abs(frame.midX - space.width / 2) < 0.001
                    : frame.minX <= 0.001 && frame.maxX >= space.width - 0.001)
            #expect(frame.height <= space.height + 0.001 ? abs(frame.midY - space.height / 2) < 0.001
                    : frame.minY <= 0.001 && frame.maxY >= space.height - 0.001)
        }

        // The whole desktop stays whole.
        var whole = DesktopViewport(picture: picture, in: CGSize(width: 874, height: 402))
        whole.resize(to: CGSize(width: 874, height: 180))
        expectNear(whole.frame, CGRect(x: 277, y: 0, width: 320, height: 180))
    }
}
