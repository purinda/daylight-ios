import CoreMedia
import Foundation
import os
import Testing
import VideoToolbox
@testable import GameStream

@Suite(.timeLimit(.minutes(1)))
struct VideoTests {
    /// A decoder, and the sizes of what it showed.
    private final class Shown: Sendable {
        let pictures = StreamPictures()
        let decoder: VideoDecoder
        private let sizes = OSAllocatedUnfairLock(initialState: [CGSize]())
        private let firsts: OSAllocatedUnfairLock<[CGSize]>

        init() {
            let firsts = OSAllocatedUnfairLock(initialState: [CGSize]())
            self.firsts = firsts
            decoder = VideoDecoder(pictures: pictures) { size in firsts.withLock { $0.append(size) } }
            pictures.show { [sizes] picture in
                let size = CGSize(width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture))
                sizes.withLock { $0.append(size) }
            }
        }

        var all: [CGSize] { sizes.withLock { $0 } }
        var first: [CGSize] { firsts.withLock { $0 } }
    }

    @Test func readsAPictureInSlices() throws {
        let unit = try VideoAccessUnit(annexB: Data([
            0, 0, 0, 0, 1, 9, 0xf0, 0, 0, 1, 0x67, 0x64, 0x11, 0, 0,
            0, 0, 0, 1, 0x68, 0x22, 0, 0, 1, 6, 0x80,
            0, 0, 0, 1, 0x65, 0, 0, 3, 1, 0x80, 0, 0, 1, 0x65, 0x33, 0, 0,
        ]))
        #expect(unit.sps == Data([0x67, 0x64, 0x11]) && unit.pps == Data([0x68, 0x22]) && unit.isRandomAccess)
        #expect(try unit.block.dataBytes() == Data([
            0, 0, 0, 2, 6, 0x80, 0, 0, 0, 6, 0x65, 0, 0, 3, 1, 0x80, 0, 0, 0, 2, 0x65, 0x33,
        ]))
    }

    @Test(arguments: [
        [], [0], [0, 0, 1], [0, 0, 1, 0x65], [0, 0, 0, 2, 0x65, 1], [0, 0, 1, 0xe5, 1], [0, 0, 1, 7, 1],
        [1, 0, 0, 1, 0x41, 1], [0, 0, 1, 0x41, 1, 0, 0, 1], [0, 0, 1, 0x65, 1, 0, 0, 1, 0x41, 1],
    ] as [[UInt8]])
    func refusesWhatIsNoPicture(_ bytes: [UInt8]) {
        #expect(throws: VideoAccessUnit.ParseError.self) { try VideoAccessUnit(annexB: Data(bytes)) }
        #expect(!Shown().decoder.take(Data(bytes), codec: kCMVideoCodecType_H264))
    }

    @Test(arguments: [[38, 1], [38, 0, 0x80], [39, 1, 0x80], [38, 9, 0x80], [64, 1, 0x80], [78, 1, 0x80]] as [[UInt8]])
    func refusesWhatIsNoHEVCPicture(_ bytes: [UInt8]) {
        #expect(throws: VideoAccessUnit.ParseError.self) {
            try VideoAccessUnit(annexB: Data([0, 0, 1] + bytes), codec: kCMVideoCodecType_HEVC)
        }
    }

    @Test(arguments: [kCMVideoCodecType_H264, kCMVideoCodecType_HEVC])
    func showsEachPictureAndTheNextSize(_ codec: CMVideoCodecType) throws {
        let shown = Shown()
        for width in [640, 320] {
            for picture in try EncodedPictures.make(width: width, height: width * 3 / 4, codec: codec) {
                #expect(shown.decoder.take(picture, codec: codec))
            }
        }
        let (large, small) = (CGSize(width: 640, height: 480), CGSize(width: 320, height: 240))
        #expect(shown.all == [large, large, small, small])
        // Only the first is announced.
        #expect(shown.first == [large])
    }

    @Test func waitsForAWholePictureAfterADamagedOne() throws {
        let shown = Shown()
        let codec = kCMVideoCodecType_H264
        let pictures = try EncodedPictures.make(count: 3)
        #expect(!shown.decoder.take(pictures[1], codec: codec), "It builds on one that never came")
        #expect(shown.decoder.take(pictures[0], codec: codec))
        #expect(!shown.decoder.take(Data([0, 0, 1, 0x41]), codec: codec))
        #expect(!shown.decoder.take(pictures[1], codec: codec))
        // The same parameter sets again start it afresh.
        #expect(shown.decoder.take(pictures[0], codec: codec))
        #expect(shown.decoder.take(pictures[1], codec: codec))
        #expect(shown.all.count == 3)
    }

    @Test func givesTheNewestPictureToWhoeverShowsNext() throws {
        let shown = Shown()
        let picture = try EncodedPictures.make(count: 1)[0]
        #expect(shown.decoder.take(picture, codec: kCMVideoCodecType_H264))
        let count = OSAllocatedUnfairLock(initialState: 0)
        shown.pictures.show { _ in count.withLock { $0 += 1 } }
        #expect(count.withLock { $0 } == 1)
        #expect(shown.decoder.take(picture, codec: kCMVideoCodecType_H264))
        #expect(count.withLock { $0 } == 2 && shown.all.count == 1)
        // Whoever shows may stop from within.
        shown.pictures.show { [pictures = shown.pictures] _ in
            count.withLock { $0 += 1 }
            pictures.show(nil)
        }
        shown.decoder.shutDown()
        shown.pictures.show { _ in count.withLock { $0 += 10 } }
        #expect(count.withLock { $0 } == 3, "Nothing is left once it has ended")
    }
}
