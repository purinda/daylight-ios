import CoreGraphics
import Testing
@testable import Daylight

/// Where a Mac's picture sits on the desktop screen, and which place in the
/// picture a point of the screen is over.
struct PictureFitTests {
    /// A Mac's picture, 16 across for each 9 down.
    private static let picture = CGSize(width: 1920, height: 1080)

    private static let spaces: [(CGSize, CGRect)] = [
        // An iPhone on its side: black at the left and right.
        (CGSize(width: 874, height: 402), CGRect(x: 239 / 3.0, y: 0, width: 2144 / 3.0, height: 402)),
        // The same iPhone upright: black above and below.
        (CGSize(width: 402, height: 874), CGRect(x: 0, y: 323.9375, width: 402, height: 226.125)),
        // Above the keyboard, on its side.
        (CGSize(width: 874, height: 180), CGRect(x: 277, y: 0, width: 320, height: 180)),
        // An iPad on its side.
        (CGSize(width: 1366, height: 1024), CGRect(x: 0, y: 127.8125, width: 1366, height: 768.375)),
        // Half an iPad's screen, in Split View.
        (CGSize(width: 678, height: 1024), CGRect(x: 0, y: 321.3125, width: 678, height: 381.375)),
        // A window of the picture's own shape: no black at all.
        (CGSize(width: 960, height: 540), CGRect(x: 0, y: 0, width: 960, height: 540))
    ]

    @Test(arguments: spaces)
    func fitsThePictureWholeInTheMiddle(space: CGSize, expected: CGRect) throws {
        let frame = try #require(PictureFit(picture: Self.picture, in: space).frame)
        #expect(isClose(frame, expected))
    }

    @Test(arguments: spaces.map(\.0) + [CGSize(width: 1, height: 3000), CGSize(width: 5000, height: 7)])
    func neverStretchesOrCropsThePicture(space: CGSize) throws {
        let frame = try #require(PictureFit(picture: Self.picture, in: space).frame)
        #expect(abs(frame.width * 9 - frame.height * 16) < 1e-6)
        // All of it is in the space, as large as will go, with the same
        // black on either side.
        #expect(frame.minX > -1e-9 && frame.minY > -1e-9)
        #expect(frame.maxX < space.width + 1e-9 && frame.maxY < space.height + 1e-9)
        #expect(abs(frame.width - space.width) < 1e-9 || abs(frame.height - space.height) < 1e-9)
        #expect(abs(frame.midX - space.width / 2) < 1e-9 && abs(frame.midY - space.height / 2) < 1e-9)
    }

    @Test func fitsAnUprightPictureBetweenBlackAtItsSides() throws {
        let fit = PictureFit(picture: CGSize(width: 1080, height: 1920), in: CGSize(width: 874, height: 402))
        #expect(isClose(try #require(fit.frame), CGRect(x: 323.9375, y: 0, width: 226.125, height: 402)))
    }

    @Test func goesByThePicturesShapeNotItsSize() {
        let space = CGSize(width: 874, height: 402)
        #expect(PictureFit(picture: CGSize(width: 1280, height: 720), in: space)
            == PictureFit(picture: CGSize(width: 3840, height: 2160), in: space))
    }

    @Test(arguments: [
        (CGSize.zero, CGSize(width: 874, height: 402)),
        (CGSize(width: 1920, height: 0), CGSize(width: 874, height: 402)),
        (CGSize(width: -1920, height: 1080), CGSize(width: 874, height: 402)),
        (CGSize(width: CGFloat.nan, height: 1080), CGSize(width: 874, height: 402)),
        (CGSize(width: 1920, height: CGFloat.infinity), CGSize(width: 874, height: 402)),
        (CGSize(width: 1920, height: 1080), CGSize.zero),
        (CGSize(width: 1920, height: 1080), CGSize(width: 874, height: -1)),
        (CGSize(width: 1920, height: 1080), CGSize(width: CGFloat.infinity, height: 402))
    ])
    func hasNowhereForAPictureOrASpaceWithoutASize(picture: CGSize, space: CGSize) {
        let fit = PictureFit(picture: picture, in: space)
        #expect(fit.frame == nil)
        #expect(fit.place(at: CGPoint(x: 1, y: 1)) == nil)
    }

    @Test func tellsThePlaceInThePictureUnderAPoint() throws {
        let fit = PictureFit(picture: Self.picture, in: CGSize(width: 874, height: 402))
        let frame = try #require(fit.frame)
        func place(_ x: Double, _ y: Double) -> PicturePlace? {
            fit.place(at: CGPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y))
        }
        #expect(isClose(place(0.5, 0.5), PicturePlace(x: 0.5, y: 0.5)))
        #expect(isClose(place(0.25, 0.75), PicturePlace(x: 0.25, y: 0.75)))
        #expect(isClose(place(0.9, 0.1), PicturePlace(x: 0.9, y: 0.1)))
        // The middle of the screen is the middle of the picture.
        #expect(isClose(fit.place(at: CGPoint(x: 437, y: 201)), PicturePlace(x: 0.5, y: 0.5)))
    }

    @Test func countsThePicturesEdgesAsThePicture() throws {
        let fit = PictureFit(picture: Self.picture, in: CGSize(width: 874, height: 402))
        let frame = try #require(fit.frame)
        #expect(fit.place(at: CGPoint(x: frame.minX, y: frame.minY)) == PicturePlace(x: 0, y: 0))
        #expect(fit.place(at: CGPoint(x: frame.maxX, y: frame.maxY)) == PicturePlace(x: 1, y: 1))
        #expect(fit.place(at: CGPoint(x: frame.maxX, y: frame.minY)) == PicturePlace(x: 1, y: 0))
        #expect(fit.place(at: CGPoint(x: frame.minX, y: frame.maxY)) == PicturePlace(x: 0, y: 1))
    }

    @Test(arguments: [
        // In the black at the left and at the right.
        CGPoint(x: 40, y: 200), CGPoint(x: 79, y: 200), CGPoint(x: 795, y: 200), CGPoint(x: 873, y: 1),
        // Off the screen.
        CGPoint(x: 437, y: -0.5), CGPoint(x: 437, y: 402.5), CGPoint(x: -1, y: 200), CGPoint(x: 900, y: 200),
        // Nowhere.
        CGPoint(x: CGFloat.nan, y: 200), CGPoint(x: 437, y: CGFloat.infinity)
    ])
    func tellsNoPlaceOutsideThePicture(point: CGPoint) {
        #expect(PictureFit(picture: Self.picture, in: CGSize(width: 874, height: 402)).place(at: point) == nil)
    }

    @Test func tellsNoPlaceInTheBlackAboveAndBelow() throws {
        let fit = PictureFit(picture: Self.picture, in: CGSize(width: 402, height: 874))
        #expect(fit.place(at: CGPoint(x: 201, y: 323)) == nil)
        #expect(fit.place(at: CGPoint(x: 201, y: 551)) == nil)
        #expect(isClose(fit.place(at: CGPoint(x: 201, y: 437)), PicturePlace(x: 0.5, y: 0.5)))
    }

    private func isClose(_ frame: CGRect, _ expected: CGRect) -> Bool {
        abs(frame.minX - expected.minX) < 1e-9 && abs(frame.minY - expected.minY) < 1e-9
            && abs(frame.width - expected.width) < 1e-9 && abs(frame.height - expected.height) < 1e-9
    }

    private func isClose(_ place: PicturePlace?, _ expected: PicturePlace) -> Bool {
        guard let place else { return false }
        return abs(place.x - expected.x) < 1e-9 && abs(place.y - expected.y) < 1e-9
    }
}
