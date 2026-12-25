import CoreVideo
import os

/// A single slot between decoder callbacks and the display. Late bursts
/// replace the waiting picture instead of adding another frame of delay.
/// The decoder never waits for the renderer or posts work to the main queue.
final class PicturePacer: Sendable {
    private struct State {
        var newest: CVPixelBuffer?
        var stamp: PictureStamp?
        var stopped = false
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let feed: PictureFeed

    init(feed: PictureFeed) {
        self.feed = feed
    }

    func offer(_ pixels: CVPixelBuffer, stamp: PictureStamp? = nil) {
        state.withLockUnchecked { state in
            guard !state.stopped else { return }
            if let stamp, let previous = state.stamp, !stamp.follows(previous) { return }
            state.newest = pixels
            state.stamp = stamp
        }
    }

    /// Called once per display tick. Take the newest picture only when
    /// the renderer can use it. An idle desktop doesn't resubmit pixels.
    func refresh() {
        guard feed.isReady else { return }
        let picture = state.withLockUnchecked { state in
            defer { state.newest = nil }
            return state.newest
        }
        if let picture { feed.show(picture) }
    }

    func stop() {
        state.withLockUnchecked { state in
            state.stopped = true
            state.newest = nil
        }
        feed.stop()
    }
}
