import CoreMedia
import Foundation
import VideoToolbox

/// Decodes a desktop's pictures, each before the next is taken.
///
/// It has no lock, so only one thread may use it at a time: the streaming
/// library's thread for pictures, and `shutDown` once that has ended.
final class VideoDecoder: @unchecked Sendable {
    private let pictures: StreamPictures
    private let first: @Sendable (CGSize) -> Void
    private var hasShown = false
    private var codec: CMVideoCodecType?
    private var vps: Data?
    private var sps: Data?
    private var pps: Data?
    private var format: CMVideoFormatDescription?
    private var session: VTDecompressionSession?

    /// Calls `first` once, with the size of the first picture.
    init(pictures: StreamPictures, first: @escaping @Sendable (CGSize) -> Void) {
        self.pictures = pictures
        self.first = first
    }

    deinit { invalidate() }

    /// Decodes and shows one picture. False if it couldn't be, and then
    /// nothing is shown until one that needs no other has come.
    func take(_ data: Data, codec: CMVideoCodecType) -> Bool {
        // The library's thread has no pool of its own, and lasts as long as
        // the desktop does.
        autoreleasepool {
            if self.codec != codec {
                invalidate()
                (vps, sps, pps) = (nil, nil, nil)
                self.codec = codec
            }
            guard let unit = try? VideoAccessUnit(annexB: data, codec: codec), let picture = decode(unit) else {
                // Later pictures may build on this one. The parameter sets
                // stay, since the next picture may come without them.
                invalidate()
                return false
            }
            if !hasShown {
                hasShown = true
                first(CGSize(width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture)))
            }
            pictures.add(picture)
            return true
        }
    }

    func shutDown() {
        invalidate()
        pictures.end()
    }

    private func decode(_ unit: VideoAccessUnit) -> CVPixelBuffer? {
        if let new = unit.vps, new != vps { vps = new; invalidate() }
        if let new = unit.sps, new != sps { sps = new; invalidate() }
        if let new = unit.pps, new != pps { pps = new; invalidate() }
        if session == nil {
            guard unit.isRandomAccess, configure() else { return nil }
        }
        guard let session, let format,
              let sample = try? CMSampleBuffer(dataBuffer: unit.block, formatDescription: format, numSamples: 1,
                                               sampleTimings: [], sampleSizes: [unit.block.dataLength])
        else { return nil }
        // With no flag to decode later, the handler has run by the time the
        // call returns.
        nonisolated(unsafe) var decoded: CVPixelBuffer?
        let status = VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [],
                                                       infoFlagsOut: nil) { status, _, picture, _, _ in
            if status == noErr { decoded = picture }
        }
        return status == noErr ? decoded : nil
    }

    private func configure() -> Bool {
        guard let sps, let pps else { return false }
        let description: CMVideoFormatDescription
        do {
            if codec == kCMVideoCodecType_HEVC {
                guard let vps else { return false }
                description = try CMVideoFormatDescription(hevcParameterSets: [vps, sps, pps])
            } else {
                description = try CMVideoFormatDescription(h264ParameterSets: [sps, pps])
            }
        } catch { return false }
        let size = description.dimensions
        guard (2...4096).contains(size.width), (2...4096).contains(size.height) else { return false }
        let attributes: [CFString: Any] = [kCVPixelBufferMetalCompatibilityKey: true,
                                           kCVPixelBufferIOSurfacePropertiesKey: [:]]
        guard VTDecompressionSessionCreate(allocator: nil, formatDescription: description, decoderSpecification: nil,
                                           imageBufferAttributes: attributes as CFDictionary, outputCallback: nil,
                                           decompressionSessionOut: &session) == noErr, let session else { return false }
        VTSessionSetProperty(session, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        format = description
        return true
    }

    private func invalidate() {
        if let session { VTDecompressionSessionInvalidate(session) }
        session = nil
        format = nil
    }
}
