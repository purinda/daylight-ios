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
        var isReadyForMoreMediaData = true
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    var asked: [Asked] { state.withLockUnchecked(\.asked) }
    var samples: [CMSampleBuffer] { state.withLockUnchecked(\.samples) }

    var isReadyForMoreMediaData: Bool {
        get { state.withLockUnchecked(\.isReadyForMoreMediaData) }
        set { state.withLockUnchecked { $0.isReadyForMoreMediaData = newValue } }
    }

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
    @MainActor
    @Test func lastScreenUsesTheNewestSubmittedDisplayAndIgnoresSkippedPictures() async throws {
        let screens = LastScreens()
        screens.synchronize([SampleMacs.pairedStudio])
        let session = try #require(screens.begin(SampleMacs.studioID))
        let renderer = StandInRenderer()
        let pacer = PicturePacer(feed: PictureFeed(renderer: renderer, lastScreen: session))
        pacer.offer(try madeUpPicture(width: 64, height: 36))
        pacer.refresh()
        pacer.offer(try madeUpPicture(width: 720, height: 1280))
        pacer.refresh()
        renderer.isReadyForMoreMediaData = false
        pacer.offer(try madeUpPicture(width: 128, height: 72))
        pacer.refresh()
        pacer.stop()
        await screens.finish(session)?.value
        let image = try #require(screens.image(for: SampleMacs.studioID))
        #expect(image.size.width == 540)
        #expect(image.size.height == 960)
    }

    #if DAYLIGHT_SESSION_DIAGNOSTICS
    @Test func blockedRendererReportsReplacementsAndOnlyActualEnqueues() throws {
        let renderer = StandInRenderer()
        let pacer = PicturePacer(feed: PictureFeed(renderer: renderer))
        let enqueued = OSAllocatedUnfairLock(initialState: 0)
        let latest = try madeUpPicture(width: 128, height: 72)
        pacer.observeSubmissions { pixels in
            #expect(CVPixelBufferGetWidth(pixels) == 128)
            enqueued.withLock { $0 += 1 }
        }
        renderer.isReadyForMoreMediaData = false
        pacer.offer(try madeUpPicture(width: 64, height: 36))
        pacer.refresh()
        pacer.offer(latest)
        #expect(pacer.diagnosticCounts.decoded == 2)
        #expect(pacer.diagnosticCounts.replaced == 1)
        #expect(enqueued.withLock { $0 } == 0)
        renderer.isReadyForMoreMediaData = true
        pacer.refresh()
        pacer.refresh()
        #expect(enqueued.withLock { $0 } == 1)
        #expect(renderer.asked == [.enqueue])
    }
    #endif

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

/// Drive a display tick at a time, independently of the simulator's refresh rate.
struct PicturePacerTests {
    @Test func alreadyDecodedPicturePaintsAtAttachmentAndLaterPicturesWaitForRefresh() throws {
        let pictures = StandInPictures()
        let renderer = StandInRenderer()
        let pacer = PicturePacer(feed: PictureFeed(renderer: renderer))
        let first = try madeUpPicture(width: 64, height: 36)
        let next = try madeUpPicture(width: 64, height: 36)
        pictures.send(first)
        pacer.start(pictures)
        defer { pictures.show(nil) }
        #expect(renderer.samples.first?.imageBuffer === first)
        pictures.send(next)
        #expect(renderer.samples.count == 1)
        pacer.refresh()
        #expect(renderer.samples.last?.imageBuffer === next)
    }

    @Test func onlyTheNewestPictureGetsTheNextRefresh() throws {
        let renderer = StandInRenderer()
        let pacer = PicturePacer(feed: PictureFeed(renderer: renderer))
        let first = try madeUpPicture(width: 64, height: 36)
        let last = try madeUpPicture(width: 64, height: 36)
        for _ in 0..<100 { pacer.offer(first) }
        pacer.offer(last)
        #expect(renderer.samples.isEmpty)
        pacer.refresh()
        pacer.refresh()
        #expect(renderer.samples.count == 1)
        #expect(renderer.samples.first?.imageBuffer === last)
    }

    @Test func rejectsLatePicturesEvenAfterPresentationAndAcrossWrap() throws {
        let renderer = StandInRenderer()
        let pacer = PicturePacer(feed: PictureFeed(renderer: renderer))
        let old = try madeUpPicture(width: 64, height: 36)
        let new = try madeUpPicture(width: 64, height: 36)
        pacer.offer(old, stamp: PictureStamp(number: .max, ticks: .max - 300))
        pacer.offer(new, stamp: PictureStamp(number: 0, ticks: 449))
        pacer.offer(old, stamp: PictureStamp(number: .max, ticks: .max - 300))
        pacer.refresh()
        pacer.offer(old, stamp: PictureStamp(number: 0, ticks: 449))
        pacer.offer(old, stamp: PictureStamp(number: 1, ticks: 300))
        pacer.refresh()
        #expect(renderer.samples.count == 1)
        #expect(renderer.samples.first?.imageBuffer === new)
        pacer.offer(old, stamp: PictureStamp(number: 2, ticks: 449))
        pacer.refresh()
        #expect(renderer.samples.count == 2)
    }

    @Test func aBusyRendererNeverBuildsABacklogAndCanRecoverFromFailure() throws {
        let renderer = StandInRenderer()
        let pacer = PicturePacer(feed: PictureFeed(renderer: renderer))
        renderer.isReadyForMoreMediaData = false
        for _ in 0..<10 {
            pacer.offer(try madeUpPicture(width: 64, height: 36))
            pacer.refresh()
        }
        let newest = try madeUpPicture(width: 64, height: 36)
        pacer.offer(newest)
        pacer.refresh()
        #expect(renderer.asked.isEmpty)
        renderer.isReadyForMoreMediaData = true
        pacer.refresh()
        #expect(renderer.asked == [.enqueue])
        #expect(renderer.samples.first?.imageBuffer === newest)
        renderer.isReadyForMoreMediaData = false
        renderer.mustBeFlushed = true
        pacer.offer(try madeUpPicture(width: 64, height: 36))
        pacer.refresh()
        #expect(renderer.asked == [.enqueue, .flush(removingPicture: false), .enqueue])
    }

    @Test func stoppingDiscardsPendingAndLatePictures() throws {
        let renderer = StandInRenderer()
        let pacer = PicturePacer(feed: PictureFeed(renderer: renderer))
        let picture = try madeUpPicture(width: 64, height: 36)
        pacer.offer(picture)
        pacer.stop()
        pacer.refresh()
        pacer.offer(picture)
        pacer.refresh()
        #expect(renderer.asked == [.flush(removingPicture: true)])
    }
}
