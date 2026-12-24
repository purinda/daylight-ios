import CoreMedia
import Foundation
import os
import Testing
import VideoToolbox

/// Pictures encoded as a GameStream host sends them.
enum EncodedPictures {
    /// `count` plain pictures. Only the first needs no other, and it comes
    /// with the parameter sets.
    static func make(width: Int = 320, height: Int = 240, count: Int = 2,
                     codec: CMVideoCodecType = kCMVideoCodecType_H264) throws -> [Data] {
        var session: VTCompressionSession?
        try #require(VTCompressionSessionCreate(
            allocator: nil, width: Int32(width), height: Int32(height), codecType: codec, encoderSpecification: nil,
            imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
            compressionSessionOut: &session) == noErr)
        let encoder = try #require(session)
        defer { VTCompressionSessionInvalidate(encoder) }
        VTSessionSetProperty(encoder, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        let result = OSAllocatedUnfairLock(initialState: [Data]())
        for index in 0..<count {
            var buffer: CVPixelBuffer?
            try #require(CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer) == noErr)
            let image = try #require(buffer)
            CVPixelBufferLockBaseAddress(image, [])
            memset(CVPixelBufferGetBaseAddress(image), Int32(60 + index * 40), CVPixelBufferGetDataSize(image))
            CVPixelBufferUnlockBaseAddress(image, [])
            try #require(VTCompressionSessionEncodeFrame(
                encoder, imageBuffer: image, presentationTimeStamp: CMTime(value: Int64(index), timescale: 60),
                duration: .invalid, frameProperties: nil, infoFlagsOut: nil) { _, _, sample in
                    if let sample, let data = annexB(sample, withParameters: index == 0) {
                        result.withLock { $0.append(data) }
                    }
                } == noErr)
        }
        try #require(VTCompressionSessionCompleteFrames(encoder, untilPresentationTimeStamp: .invalid) == noErr)
        let pictures = result.withLock { $0 }
        try #require(pictures.count == count)
        return pictures
    }

    private static func annexB(_ sample: CMSampleBuffer, withParameters: Bool) -> Data? {
        guard let format = sample.formatDescription, let units = try? sample.dataBuffer?.dataBytes() else { return nil }
        var data = Data()
        if withParameters {
            for parameter in format.parameterSets { data += [0, 0, 0, 1] + parameter }
        }
        var cursor = 0
        while cursor + 4 <= units.count {
            let count = units[cursor..<(cursor + 4)].reduce(0) { $0 * 256 + Int($1) }
            cursor += 4
            guard cursor + count <= units.count else { return nil }
            data += [0, 0, 1] + units[cursor..<(cursor + count)]
            cursor += count
        }
        return data
    }
}
