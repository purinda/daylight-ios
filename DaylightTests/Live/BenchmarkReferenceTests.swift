#if DAYLIGHT_SESSION_DIAGNOSTICS
import CoreVideo
import Foundation
import Testing
import VideoToolbox
@testable import Daylight

struct BenchmarkReferenceTests {
    /// Build a synthetic NV12 fixture independently of the reader.
    func frame(tick: Int, ordinal: Int = 0, corruption: Int = 0, flat: Bool = false,
               detailTick: Int? = nil, bias: Int = 0, full: Bool = false) throws -> CVPixelBuffer {
        var storage: CVPixelBuffer?
        let format = full ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let status = CVPixelBufferCreate(nil, 1920, 1080, format, nil, &storage)
        try #require(status == kCVReturnSuccess)
        let buffer = try #require(storage)
        try #require(CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess)
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let y = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 0)).assumingMemoryBound(to: UInt8.self)
        let uv = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 1)).assumingMemoryBound(to: UInt8.self)
        let strideY = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let strideUV = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        memset(y, 16, strideY * 1080)
        memset(uv, 128, strideUV * 540)
        let checksum = 0xA5 ^ (ordinal / 256) ^ (ordinal % 256) ^ (tick / 256) ^ (tick % 256)
        let word = (0xD70000000000 + (ordinal << 24) + 256 * tick + checksum) ^ corruption
        for bit in 0..<48 {
            let on = word & (1 << (47 - bit)) != 0
            for row in 24..<88 {
                let bright = on == (row < 56)
                let luma: Int32 = flat ? 128 : (bright ? 224 : 32)
                memset(y.advanced(by: row * strideY + 600 + bit * 16), luma, 16)
            }
        }
        let movement = 2 * (detailTick ?? tick)
        for row in 0..<64 {
            for x in 0..<384 {
                let value = (((x + movement) / 8) ^ (row / 8)) & 1 == 0 ? 192 : 64
                let sample = full ? Int((Double(value - 16) * 255 / 219).rounded()) : value
                y[(row + 24) * strideY + 1424 + x] = UInt8(sample + bias)
            }
        }
        for row in 0..<32 {
            for column in 0..<192 {
                let blue = (((2 * column + movement) / 32) ^ (row / 16)) & 1 == 0
                let offset = (blue ? 1 : -1) * (full ? 36 : 32)
                let index = (row + 12) * strideUV + 1424 + 2 * column
                uv[index] = UInt8(128 + offset + bias)
                uv[index + 1] = UInt8(128 - offset + bias)
            }
        }
        return buffer
    }

    /// Exercise the converted path even on simulators that decode directly to 420v.
    @Test func readsMarkersInAnAlternateDecoderSurface() throws {
        var buffer: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
        try #require(CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, attributes, &buffer) == 0)
        let pixels = try #require(buffer)
        var transfer: VTPixelTransferSession?
        try #require(VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &transfer) == 0)
        let copy = try #require(transfer)
        defer { VTPixelTransferSessionInvalidate(copy) }
        var reference = BenchmarkReference(limit: 3)
        for i in 0..<3 {
            let source = try frame(tick: 501 + i, ordinal: i, corruption: i == 1 ? 1 : 0)
            try #require(VTPixelTransferSessionTransferImage(copy, from: source, to: pixels) == 0)
            reference.sample(pixels)
        }
        let result = reference.summary
        #expect(result.ids == [0, -1, 2])
        #expect(result.ticks == [501, -1, 503])
        #expect(result.detailSamples == 1)
        #expect(result.diagnostics.format == "BGRA")
        #expect(result.diagnostics.fallbackFrames == 3)
        #expect(result.diagnostics.unreadable == 1)
        #expect(result.diagnostics.rejectedReason == "checksum")
        #expect(result.diagnostics.sampleP95Ms != nil)
    }

    @Test func preservesIndicesWhenTheReaderCannotKeepUp() throws {
        let worker = DispatchQueue(label: "test.benchmark.backlog")
        let reader = BenchmarkSampler(limit: 7, queue: worker)
        let pixels = try frame(tick: 73, ordinal: 41)
        worker.suspend()
        for i in 0..<4 { reader.submit(pixels, index: i) }
        worker.resume()
        worker.sync {}
        reader.submit(try frame(tick: 77, ordinal: 45), index: 4)
        let result = reader.finish(count: 7)
        #expect(result.ids == [41, 41, -1, -1, 45, -1, -1])
        #expect(result.diagnostics.droppedSamples == 4)
        #expect(result.diagnostics.unreadable == 4)
        #expect(result.diagnostics.fallbackFrames == 0)
        #expect(result.diagnostics.rejections == ["backlog": 4])
    }

    @Test func readsKnownTicksAndKeepsCorruptSubmissionsInOrder() throws {
        var reference = BenchmarkReference(limit: 9)
        reference.sample(try frame(tick: 0xA13F, corruption: 1))
        #expect(reference.summary.detailSamples == 0)
        #expect(reference.summary.lumaPsnrDb == nil)
        reference.sample(try frame(tick: 0xA13F, ordinal: 0x12FF))
        reference.sample(try frame(tick: 0xA13F, ordinal: 0x1300))
        reference.sample(try frame(tick: 0, corruption: 1 << 47))
        reference.sample(try frame(tick: 0, corruption: 1 << 36))
        reference.sample(try frame(tick: 0, corruption: 1 << 22))
        reference.sample(try frame(tick: 0, flat: true))
        reference.sample(try frame(tick: 0))
        reference.sample(try frame(tick: 65535, ordinal: 65535))
        #expect(reference.summary.ids == [-1, 0x12FF, 0x1300, -1, -1, -1, -1, 0, 65535])
        #expect(reference.summary.ticks == [-1, 0xA13F, 0xA13F, -1, -1, -1, -1, 0, 65535])
    }

    @Test func knownErrorHasSeparateLumaAndChromaPeaks() throws {
        var reference = BenchmarkReference(limit: 31)
        let pixels = try frame(tick: 513, bias: 3)
        for _ in 0..<32 { reference.sample(pixels) }
        let summary = reference.summary
        #expect(summary.ticks.count == 31)
        #expect(summary.ids.count == summary.ticks.count)
        #expect(summary.detailSamples == 3)
        let y = try #require(summary.lumaPsnrDb)
        let uv = try #require(summary.chromaPsnrDb)
        #expect(abs(y - 20 * log10(219.0 / 3)) < 0.001)
        #expect(abs(uv - 20 * log10(224.0 / 3)) < 0.001)
    }

    @Test func detectsOneTickOldDetailAndNormalisesFullRange() throws {
        for full in [false, true] {
            var matched = BenchmarkReference(limit: 1)
            matched.sample(try frame(tick: 73, full: full))
            let matchedY = try #require(matched.summary.lumaPsnrDb)
            let matchedUV = try #require(matched.summary.chromaPsnrDb)
            #expect(matchedY > 50 && matchedUV > 50)
            var stale = BenchmarkReference(limit: 1)
            stale.sample(try frame(tick: 73, detailTick: 72, full: full))
            let staleY = try #require(stale.summary.lumaPsnrDb)
            let staleUV = try #require(stale.summary.chromaPsnrDb)
            #expect(staleY < 20 && staleUV < 30)
        }
    }
}
#endif
