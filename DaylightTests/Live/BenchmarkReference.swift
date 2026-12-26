#if DAYLIGHT_SESSION_DIAGNOSTICS
import CoreVideo
import Foundation

/// Reads only the synthetic reference-v2 pattern from the exact buffer
/// enqueued by PictureFeed. No frame, plane or user input is retained.
struct BenchmarkReference: Sendable {
    struct Summary: Encodable, Sendable {
        /// One per renderer submission in order. Keep unreadable entries
        /// so corrupt IDs cannot silently turn into apparent skipped frames.
        let ids: [Int]
        /// Motion follows source time. Two distinct frames can share a tick.
        let ticks: [Int]
        let detailSamples: Int
        let lumaPsnrDb: Double?
        let chromaPsnrDb: Double?
    }

    private let limit: Int
    private var ids: [Int] = []
    private var ticks: [Int] = []
    private var samples = 0
    private var lumaError = 0.0
    private var chromaError = 0.0

    init(limit: Int) {
        self.limit = limit
        ids.reserveCapacity(limit)
        ticks.reserveCapacity(limit)
    }

    var summary: Summary {
        let sites = samples * (384 / 4) * (64 / 4)
        func psnr(_ sum: Double, _ count: Int, peak: Double) -> Double? {
            guard count > 0 else { return nil }
            guard sum > 0 else { return 100 }
            return min(100, 10 * log10(peak * peak * Double(count) / sum))
        }
        return Summary(ids: ids, ticks: ticks, detailSamples: samples,
                       lumaPsnrDb: psnr(lumaError, sites, peak: 219),
                       chromaPsnrDb: psnr(chromaError, sites * 2, peak: 224))
    }

    mutating func sample(_ pixels: CVPixelBuffer) {
        guard ticks.count < limit else { return }
        let index = ticks.count
        ids.append(-1)
        ticks.append(-1)
        let format = CVPixelBufferGetPixelFormatType(pixels)
        let full = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        guard full || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferGetPlaneCount(pixels) == 2,
              CVPixelBufferGetWidthOfPlane(pixels, 0) >= 1808, CVPixelBufferGetHeightOfPlane(pixels, 0) >= 88,
              CVPixelBufferGetWidthOfPlane(pixels, 1) >= 904, CVPixelBufferGetHeightOfPlane(pixels, 1) >= 44,
              CVPixelBufferLockBaseAddress(pixels, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let y = CVPixelBufferGetBaseAddressOfPlane(pixels, 0)?.assumingMemoryBound(to: UInt8.self) else { return }
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0)
        guard let (ordinal, tick) = Self.readMarker(y, stride: yStride) else { return }
        ids[index] = ordinal
        ticks[index] = tick
        guard index.isMultiple(of: 15),
              let uv = CVPixelBufferGetBaseAddressOfPlane(pixels, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(pixels, 1)

        // Every 15th submission, one luma value and its Cb/Cr pair per
        // 4x4 cell. Stagger x by row to cover both sides of moving edges
        // even in one frame. Rotate through all 16 offsets over time.
        let phase = samples % 16
        for row in 0..<16 {
            let localY = row * 4 + phase / 4
            let luma = y.advanced(by: (24 + localY) * yStride + 1424)
            let chroma = uv.advanced(by: (12 + localY / 2) * uvStride + 1424)
            let offset = (phase + row) % 4
            for column in 0..<96 {
                let x = column * 4 + offset
                let pair = x & ~1
                let expectedY = ((x + tick * 2) / 8 + localY / 8).isMultiple(of: 2) ? 192.0 : 64.0
                let blue = ((pair + tick * 2) / 32 + localY / 32).isMultiple(of: 2)
                let errorY = (full ? Double(luma[x]) * 219 / 255 + 16 : Double(luma[x])) - expectedY
                let scale = full ? 224.0 / 255 : 1.0
                let errorCb = (Double(chroma[pair]) - 128) * scale - (blue ? 32 : -32)
                let errorCr = (Double(chroma[pair + 1]) - 128) * scale - (blue ? -32 : 32)
                lumaError += errorY * errorY
                chromaError += errorCb * errorCb + errorCr * errorCr
            }
        }
        samples += 1
    }

    /// Compare four pixels near each bit's centre to its inverted copy.
    /// A blurred or flat marker is unknown even if its checksum would pass.
    private static func readMarker(_ y: UnsafePointer<UInt8>, stride: Int) -> (ordinal: Int, tick: Int)? {
        var word = 0
        for bit in 0..<48 {
            let x = 600 + 16 * bit + 8
            func sum(_ row: Int) -> Int {
                let p = y.advanced(by: row * stride + x)
                return Int(p[-1]) + Int(p[0]) + Int(p[stride - 1]) + Int(p[stride])
            }
            let contrast = sum(40) - sum(72)
            guard abs(contrast) >= 4 * 80 else { return nil }
            word = word * 2 + (contrast > 0 ? 1 : 0)
        }
        let idHigh = (word >> 32) & 255
        let idLow = (word >> 24) & 255
        let tickHigh = (word >> 16) & 255
        let tickLow = (word >> 8) & 255
        let checksum = 0xA5 ^ idHigh ^ idLow ^ tickHigh ^ tickLow
        guard (word >> 40) == 0xD7, (word & 255) == checksum else { return nil }
        return (idHigh * 256 + idLow, tickHigh * 256 + tickLow)
    }
}
#endif
