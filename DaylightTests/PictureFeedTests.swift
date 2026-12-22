import CoreMedia
import CoreVideo
import os
import Testing
@testable import Daylight

/// What a feed asked of what draws its pictures.
private enum Asked: Equatable {
    case enqueue
    case flush(removingPicture: Bool)
}

/// A renderer that keeps what it was asked, in place of a display layer's.
private final class StandInRenderer: PictureRendering {
    private struct State {
        var asked: [Asked] = []
        var samples: [CMSampleBuffer] = []
        var mustBeFlushed = false
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    var asked: [Asked] { state.withLockUnchecked(\.asked) }
    var samples: [CMSampleBuffer] { state.withLockUnchecked(\.samples) }

    var mustBeFlushed: Bool {
        get { state.withLockUnchecked(\.mustBeFlushed) }
        set { state.withLockUnchecked { $0.mustBeFlushed = newValue } }
    }

    func enqueue(_ sample: CMSampleBuffer) {
        state.withLockUnchecked {
            $0.asked.append(.enqueue)
            $0.samples.append(sample)
        }
    }

    func flush(removingPicture: Bool) {
        state.withLockUnchecked {
            $0.asked.append(.flush(removingPicture: removingPicture))
            // A flush is what lets a real one go on.
            $0.mustBeFlushed = false
        }
    }
}

/// How a desktop's pictures reach what draws them.
struct PictureFeedTests {
    @Test func givesEachPictureAtOnceAsItCame() throws {
        let renderer = StandInRenderer()
        let feed = PictureFeed(renderer: renderer)
        let first = try madeUpPicture(width: 64, height: 36)
        let second = try madeUpPicture(width: 64, height: 36)

        feed.show(first)
        #expect(renderer.asked == [.enqueue])
        feed.show(second)
        #expect(renderer.asked == [.enqueue, .enqueue])

        // The same pixels, not a copy of them.
        #expect(renderer.samples.map(\.imageBuffer) == [first, second])
        #expect(renderer.samples[0].imageBuffer === first && renderer.samples[1].imageBuffer === second)
    }

    /// With no time to wait for and this mark, a display layer shows a
    /// picture as soon as it has it, in place of any before.
    @Test func marksEachPictureToBeShownAtOnce() throws {
        let renderer = StandInRenderer()
        PictureFeed(renderer: renderer).show(try madeUpPicture(width: 64, height: 36))

        let sample = try #require(renderer.samples.first)
        #expect(sample.sampleAttachments.first?[.displayImmediately] as? Bool == true)
        #expect(!sample.presentationTimeStamp.isValid)
        #expect(sample.numSamples == 1)
    }

    @Test func describesAPictureOfAnotherSizeAnew() throws {
        let renderer = StandInRenderer()
        let feed = PictureFeed(renderer: renderer)
        feed.show(try madeUpPicture(width: 64, height: 36))
        feed.show(try madeUpPicture(width: 64, height: 36))
        feed.show(try madeUpPicture(width: 128, height: 72))

        let formats = try renderer.samples.map { try #require($0.formatDescription) }
        #expect(formats.map(\.dimensions.width) == [64, 64, 128])
        #expect(formats.map(\.dimensions.height) == [36, 36, 72])
        // Pictures that are alike share one description.
        #expect(formats[0] === formats[1])
    }

    @Test func flushesARendererThatFailedAndGoesOnFromThePictureInHand() throws {
        let renderer = StandInRenderer()
        let feed = PictureFeed(renderer: renderer)
        feed.show(try madeUpPicture(width: 64, height: 36))

        renderer.mustBeFlushed = true
        let next = try madeUpPicture(width: 64, height: 36)
        feed.show(next)
        // The picture on screen stays until the next one takes its place.
        #expect(renderer.asked == [.enqueue, .flush(removingPicture: false), .enqueue])
        #expect(renderer.samples.last?.imageBuffer === next)

        feed.show(try madeUpPicture(width: 64, height: 36))
        #expect(renderer.asked == [.enqueue, .flush(removingPicture: false), .enqueue, .enqueue])
    }

    @Test func letsGoOfThePictureWhenItStopsAndShowsNoMore() throws {
        let renderer = StandInRenderer()
        let feed = PictureFeed(renderer: renderer)
        feed.show(try madeUpPicture(width: 64, height: 36))

        feed.stop()
        #expect(renderer.asked == [.enqueue, .flush(removingPicture: true)])

        // A picture that was already on its way when the desktop went.
        feed.show(try madeUpPicture(width: 64, height: 36))
        renderer.mustBeFlushed = true
        feed.show(try madeUpPicture(width: 64, height: 36))
        feed.stop()
        #expect(renderer.asked == [.enqueue, .flush(removingPicture: true)])
    }

    @Test func takesPicturesFromManyThreadsAtOnce() async throws {
        let renderer = StandInRenderer()
        let feed = PictureFeed(renderer: renderer)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    let picture = try madeUpPicture(width: 64, height: 36)
                    for _ in 0..<50 { feed.show(picture) }
                }
            }
            try await group.waitForAll()
        }
        #expect(renderer.asked == Array(repeating: .enqueue, count: 400))
    }
}
