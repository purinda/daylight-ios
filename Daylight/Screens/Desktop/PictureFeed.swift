import AVFoundation
import CoreMedia
import CoreVideo
import os

/// What draws pictures on the screen: a display layer's renderer, or a
/// stand-in for it in tests.
protocol PictureRendering: AnyObject {
    /// Whether it failed, or lost what it had, as it does when the app
    /// comes back from the background. It then shows nothing more until it
    /// is flushed.
    var mustBeFlushed: Bool { get }

    var isReadyForMoreMediaData: Bool { get }

    /// Takes a picture to show.
    func enqueue(_ sample: CMSampleBuffer)

    /// Lets go of every picture it was given and hasn't shown, and of the
    /// one it shows too if `removingPicture`.
    func flush(removingPicture: Bool)
}

extension AVSampleBufferVideoRenderer: PictureRendering {
    var mustBeFlushed: Bool {
        status == .failed || requiresFlushToResumeDecoding
    }

    func flush(removingPicture: Bool) {
        if removingPicture {
            flush(removingDisplayedImage: true, completionHandler: nil)
        } else {
            // This one has finished when it returns, so the next picture
            // can follow at once.
            flush()
        }
    }
}

/// Gives a desktop's pictures to what draws them, each as soon as it comes
/// and in place of the one before.
///
/// Nothing waits here and no pixels are copied: a picture goes to the
/// renderer as the decoder made it, on the calling thread, marked to be
/// shown at once. A renderer that failed is flushed, and goes on from the
/// picture in hand.
final class PictureFeed: Sendable {
    private struct State {
        let renderer: any PictureRendering
        /// What the last picture was like, kept while pictures are alike.
        var format: CMVideoFormatDescription?
        var stopped = false
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        var submitted: (@Sendable (CVPixelBuffer) -> Void)?
        #endif
    }

    // The renderer isn't Sendable, but a display layer's renderer takes
    // pictures from any thread. The lock keeps one picture from arriving
    // while another does, or while the renderer is flushed.
    private let state: OSAllocatedUnfairLock<State>

    #if DAYLIGHT_SESSION_DIAGNOSTICS
    /// This observes enqueue, which is earlier than physical presentation.
    func observeSubmissions(_ observe: (@Sendable (CVPixelBuffer) -> Void)?) {
        state.withLockUnchecked { $0.submitted = observe }
    }
    #endif

    private let lastScreen: LastScreenCapture?

    init(renderer: any PictureRendering, lastScreen: LastScreenCapture? = nil) {
        self.lastScreen = lastScreen
        state = OSAllocatedUnfairLock(uncheckedState: State(renderer: renderer))
    }

    /// When the display is behind, keep only the latest decoded picture
    /// outside the renderer. A failed renderer can resume after a flush.
    var isReady: Bool {
        state.withLockUnchecked { state in
            !state.stopped && (state.renderer.mustBeFlushed || state.renderer.isReadyForMoreMediaData)
        }
    }

    /// Shows `pixels` now. Does nothing once stopped.
    func show(_ pixels: CVPixelBuffer) {
        state.withLockUnchecked { state in
            guard !state.stopped else { return }
            if state.renderer.mustBeFlushed {
                state.renderer.flush(removingPicture: false)
            }
            guard let sample = Self.sample(of: pixels, like: &state.format) else { return }
            state.renderer.enqueue(sample)
            lastScreen?.submitted(pixels)
            #if DAYLIGHT_SESSION_DIAGNOSTICS
            state.submitted?(pixels)
            #endif
        }
    }

    /// Shows no more, and has the renderer let go of the picture it shows.
    func stop() {
        state.withLockUnchecked { state in
            guard !state.stopped else { return }
            state.stopped = true
            state.format = nil
            state.renderer.flush(removingPicture: true)
        }
    }

    /// `pixels` as a renderer takes a picture: the same pixels, with no time
    /// to wait for, marked to be shown as soon as they arrive. `format`
    /// describes the last picture, and is made again only when `pixels`
    /// differ from it.
    private static func sample(of pixels: CVPixelBuffer,
                               like format: inout CMVideoFormatDescription?) -> CMSampleBuffer? {
        if format.map({ !CMVideoFormatDescriptionMatchesImageBuffer($0, imageBuffer: pixels) }) ?? true {
            format = try? CMVideoFormatDescription(imageBuffer: pixels)
        }
        guard let format,
              let sample = try? CMSampleBuffer(imageBuffer: pixels, formatDescription: format,
                                               sampleTiming: .invalid),
              !sample.sampleAttachments.isEmpty else { return nil }
        sample.sampleAttachments[0][.displayImmediately] = true
        return sample
    }
}
