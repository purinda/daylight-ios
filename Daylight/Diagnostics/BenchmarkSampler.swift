#if DAYLIGHT_SESSION_DIAGNOSTICS
import CoreVideo
import Foundation
import VideoToolbox

/// A transfer reads from the decoder's original buffer without changing it.
/// Keep the full pixel grid for both the marker and the colour comparison.
/// The owner serialises access to the session and its single scratch buffer.
final class BenchmarkTransfer {
    private var session: VTPixelTransferSession?
    private var destination: CVPixelBuffer?

    deinit {
        if let session { VTPixelTransferSessionInvalidate(session) }
    }

    func readable(_ source: CVPixelBuffer) throws -> CVPixelBuffer {
        if session == nil {
            guard VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session) == noErr else {
                throw SampleFailure.transferSetup
            }
        }
        guard let session else { throw SampleFailure.transferSetup }
        let width = CVPixelBufferGetWidth(source)
        let height = CVPixelBufferGetHeight(source)
        if destination.map({ CVPixelBufferGetWidth($0) != width || CVPixelBufferGetHeight($0) != height }) ?? true {
            let properties = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
            var result: CVPixelBuffer?
            guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                      properties, &result) == kCVReturnSuccess else {
                throw SampleFailure.allocation
            }
            destination = result
        }
        guard let destination else { throw SampleFailure.allocation }
        guard VTPixelTransferSessionTransferImage(session, from: source, to: destination) == noErr else {
            throw SampleFailure.transfer
        }
        return destination
    }
}

enum SampleFailure: String, Error {
    case geometry, layout, lock, baseAddress, transferSetup, allocation, transfer
    case contrast, signature, checksum, backlog
}

/// All mutable state lives on the serial worker. Retain at most two
/// read-only submissions. Never block the display waiting for a slot.
final class BenchmarkSampler: @unchecked Sendable {
    private struct Submission: @unchecked Sendable {
        let pixels: CVPixelBuffer
    }

    private let queue: DispatchQueue
    private let capacity = DispatchSemaphore(value: 2)
    private var reference: BenchmarkReference

    init(limit: Int, queue: DispatchQueue = DispatchQueue(label: "daylight.benchmark.reader", qos: .userInitiated)) {
        self.queue = queue
        reference = BenchmarkReference(limit: limit)
    }

    func submit(_ pixels: CVPixelBuffer, index: Int) {
        guard capacity.wait(timeout: .now()) == .success else { return }
        let item = Submission(pixels: pixels)
        queue.async { [self] in
            defer { capacity.signal() }
            reference.pad(to: index)
            reference.sample(item.pixels)
        }
    }

    /// The observer has been detached. Drain the two bounded slots and
    /// account for any rejected submissions at the very end of the run.
    func finish(count: Int) -> BenchmarkReference.Summary {
        queue.sync {
            reference.pad(to: count)
            return reference.summary
        }
    }
}
#endif
