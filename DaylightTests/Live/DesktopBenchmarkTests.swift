#if DAYLIGHT_SESSION_DIAGNOSTICS
import CoreVideo
import Foundation
import Testing
@testable import Daylight

struct DesktopBenchmarkTests {
    @MainActor @Test func budgetsTheFullSoakAndBoundsOversizedProfiles() throws {
        #expect(DesktopBenchmark.sampleLimit(durationMs: 0) == nil)
        #expect(DesktopBenchmark.sampleLimit(durationMs: 15_000) == 4_096)
        #expect(DesktopBenchmark.sampleLimit(durationMs: 180_001) == nil)
        let limit = try #require(DesktopBenchmark.sampleLimit(durationMs: 180_000))
        #expect(limit > 180 * 120)
        let times = (0..<(180 * 60)).map { Double($0) * 1_000 / 60 }
        let result = BenchmarkPacing(submitted: times, durationMs: 180_000)
        #expect(result.stalls100 == 0)
        #expect(result.intervals.count == 10_799)
    }

    @Test func capturesInitialAndTerminalFreezesWithoutInflatingIntervalQuantiles() {
        let result = BenchmarkPacing(submitted: [350, 367, 490], durationMs: 700)
        #expect(result.intervals == [17, 123])
        #expect(result.longestGapMs == 350)
        #expect(result.stalls100 == 3)
        #expect(result.stalls250 == 1)
        #expect(result.stalledMs == 383)
    }

    @Test func stalledForTheWholeWindow() {
        let result = BenchmarkPacing(submitted: [], durationMs: 2000)
        #expect(result.intervals.isEmpty)
        #expect(result.longestGapMs == 2000)
        #expect(result.stalls100 == 1)
        #expect(result.stalls250 == 1)
        #expect(result.stalledMs == 1900)
    }

    @Test func lumaReferenceAndKnownErrorUseVideoRange() throws {
        var storage: CVPixelBuffer?
        let format = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let status = CVPixelBufferCreate(nil, 640, 360, format, nil, &storage)
        try #require(status == kCVReturnSuccess)
        let buffer = try #require(storage)
        for bias in [0, 3] {
            try #require(CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess)
            let base = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 0))
            let stride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
            for row in 24..<88 {
                for tile in 0..<8 {
                    memset(base.advanced(by: row * stride + 32 + tile * 64), Int32(24 + tile * 28 + bias), 64)
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            var patch = BenchmarkPatch()
            #expect(patch.psnr == nil)
            patch.sample(buffer)
            let measured = try #require(patch.psnr)
            let expected = bias == 0 ? 100 : 20 * log10(219.0 / 3)
            #expect(abs(measured - expected) < 0.001)
        }
    }
}
#endif
