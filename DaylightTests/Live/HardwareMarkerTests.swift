#if DAYLIGHT_SESSION_DIAGNOSTICS
import CoreMedia
import CoreVideo
import Foundation
import os
import Testing
import VideoToolbox
#if canImport(Daylight)
@testable import Daylight
#endif

/// A local HEVC round trip. The decoder chooses its own output just as it
/// does in DaylightKit. A simulator may choose a different format or codec
/// implementation from a physical device.
struct HardwareMarkerTests {
    @Test func readsNativeHEVCMarkers() throws {
        var made: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil, width: 1920, height: 1080, codecType: kCMVideoCodecType_HEVC,
            encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil,
            outputCallback: nil, refcon: nil, compressionSessionOut: &made)
        try #require(status == noErr)
        let encoder = try #require(made)
        defer { VTCompressionSessionInvalidate(encoder) }
        for (key, value) in [(kVTCompressionPropertyKey_RealTime, kCFBooleanTrue as CFTypeRef),
                             (kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse),
                             (kVTCompressionPropertyKey_AverageBitRate, 5_000_000 as CFNumber),
                             (kVTCompressionPropertyKey_ExpectedFrameRate, 60 as CFNumber)] {
            let result = VTSessionSetProperty(encoder, key: key, value: value)
            try #require(result == noErr)
        }

        // The first submission also measures detail. Change both fields
        // on the next picture so a stale conversion cannot pass.
        let fixture = BenchmarkReferenceTests()
        let first = try encode(fixture.frame(tick: 513, ordinal: 255), index: 0, using: encoder)
        let second = try encode(fixture.frame(tick: 515, ordinal: 256), index: 1, using: encoder)
        let format = try #require(first.formatDescription)
        let decoder = try makeDecoder(format)
        defer { VTDecompressionSessionInvalidate(decoder) }
        var accelerated: Unmanaged<CFTypeRef>?
        let property = kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder
        withUnsafeMutablePointer(to: &accelerated) {
            _ = VTSessionCopyProperty(decoder, key: property, allocator: nil, valueOut: $0)
        }
        let hardware = accelerated?.takeRetainedValue() as? Bool
        let reader = BenchmarkSampler(limit: 2)
        for (index, sample) in [first, second].enumerated() {
            let pixels = try decode(sample, using: decoder)
            let code = CVPixelBufferGetPixelFormatType(pixels)
            let name = withUnsafeBytes(of: code.bigEndian) { String(decoding: $0, as: UTF8.self) }
            print("HEVC marker FourCC=\(name) (\(code)), hardware=\(String(describing: hardware))")
            reader.submit(pixels, index: index)
        }
        let result = reader.finish(count: 2)
        try #require(result.ids == [255, 256])
        try #require(result.ticks == [513, 515])
        try #require(result.detailSamples == 1)
        let y = try #require(result.lumaPsnrDb)
        let uv = try #require(result.chromaPsnrDb)
        try #require(y.isFinite && y > 0 && y <= 100)
        try #require(uv.isFinite && uv > 0 && uv <= 100)
    }

    private func encode(_ image: CVPixelBuffer, index: Int64,
                        using encoder: VTCompressionSession) throws -> CMSampleBuffer {
        let output = OSAllocatedUnfairLock(uncheckedState: Optional<CMSampleBuffer>.none)
        let status = VTCompressionSessionEncodeFrame(
            encoder, imageBuffer: image, presentationTimeStamp: CMTime(value: index, timescale: 60),
            duration: .invalid, frameProperties: nil, infoFlagsOut: nil
        ) { result, flags, sample in
            guard result == noErr, !flags.contains(.frameDropped) else { return }
            output.withLockUnchecked { $0 = sample }
        }
        try #require(status == noErr)
        let drained = VTCompressionSessionCompleteFrames(encoder, untilPresentationTimeStamp: .invalid)
        try #require(drained == noErr)
        return try #require(output.withLockUnchecked { $0 })
    }

    private func makeDecoder(_ format: CMVideoFormatDescription) throws -> VTDecompressionSession {
        let specification = [kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder: true] as CFDictionary
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
                          kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary
        var made: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(
            allocator: nil, formatDescription: format, decoderSpecification: specification,
            imageBufferAttributes: attributes, outputCallback: nil, decompressionSessionOut: &made)
        try #require(status == noErr)
        let decoder = try #require(made)
        VTSessionSetProperty(decoder, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        return decoder
    }

    private func decode(_ sample: CMSampleBuffer, using decoder: VTDecompressionSession) throws -> CVPixelBuffer {
        let output = OSAllocatedUnfairLock(uncheckedState: Optional<CVPixelBuffer>.none)
        let status = VTDecompressionSessionDecodeFrame(
            decoder, sampleBuffer: sample, flags: [._EnableAsynchronousDecompression, ._1xRealTimePlayback],
            infoFlagsOut: nil
        ) { result, flags, pixels, _, _ in
            guard result == noErr, !flags.contains(.frameDropped) else { return }
            output.withLockUnchecked { $0 = pixels }
        }
        try #require(status == noErr)
        let drained = VTDecompressionSessionWaitForAsynchronousFrames(decoder)
        try #require(drained == noErr)
        return try #require(output.withLockUnchecked { $0 })
    }
}
#endif
