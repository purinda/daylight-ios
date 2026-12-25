import CoreVideo

/// The order and 90 kHz capture time of a picture in one direct session.
/// Both counters wrap independently. A repeated timestamp can still be a
/// new picture, but an older one must never replace a newer picture.
struct PictureStamp: Sendable, Equatable {
    let number: UInt32
    let ticks: UInt32

    func follows(_ previous: PictureStamp) -> Bool {
        Int32(bitPattern: number &- previous.number) > 0 &&
            Int32(bitPattern: ticks &- previous.ticks) >= 0
    }
}

/// Direct sessions carry timing alongside the pixels. Both ways of
/// subscribing replace the same single callback, including on stop.
protocol TimedDesktopPictures: DesktopPictures {
    var frameRate: Int { get }
    func showTimed(_ show: (@Sendable (CVPixelBuffer, PictureStamp) -> Void)?)
}

extension TimedDesktopPictures {
    func show(_ show: (@Sendable (CVPixelBuffer) -> Void)?) {
        guard let show else { return showTimed(nil) }
        showTimed { pixels, _ in show(pixels) }
    }
}
