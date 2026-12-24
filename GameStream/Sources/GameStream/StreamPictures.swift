import CoreVideo
import Foundation

/// A desktop's pictures, as they are decoded.
public final class StreamPictures: @unchecked Sendable {
    // Held while a picture is shown, so that one that was replaced isn't
    // called again. `show` may itself call `show`, hence recursive.
    private let lock = NSRecursiveLock()
    private var newest: CVPixelBuffer?
    private var show: (@Sendable (CVPixelBuffer) -> Void)?

    /// Gives `show` the newest picture at once, and then each later one, in
    /// order and one at a time. It takes the place of the `show` given
    /// before, which isn't called again once this returns.
    public func show(_ show: (@Sendable (CVPixelBuffer) -> Void)?) {
        lock.withLock {
            self.show = show
            if let newest { show?(newest) }
        }
    }

    func add(_ picture: CVPixelBuffer) {
        lock.withLock {
            newest = picture
            show?(picture)
        }
    }

    /// Lets go of the last picture and whoever showed it.
    func end() {
        lock.withLock { (newest, show) = (nil, nil) }
    }
}
