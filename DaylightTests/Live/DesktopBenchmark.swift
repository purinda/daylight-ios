#if DAYLIGHT_SESSION_DIAGNOSTICS
import AVFoundation
import CoreVideo
import Darwin
import Foundation
import os
import Testing
import UIKit
@testable import Daylight
import DaylightDirect

/// The existing authenticated loopback fixture, driven by a synthetic
/// desktop and fixed finger strokes. Neither the system nor the user is
/// sent input. Keep only aggregate metrics beyond this test.
@MainActor
enum DesktopBenchmark {
    /// Budget two observations per 60 Hz tick, with room for scheduling
    /// jitter. Reject overflow instead of silently losing the session tail.
    static func sampleLimit(durationMs: Int) -> Int? {
        guard (1...180_000).contains(durationMs) else { return nil }
        return max(4_096, (durationMs / 1_000 + 1) * 120)
    }

    private struct Profile: Decodable {
        let durationMs: Int
        let scenario: String
        let seed: Int
        let workload: String?
    }

    private struct Result: Encodable {
        let scenario: String
        let seed: Int
        let attemptID: UUID
        let durationMs, startupMs: Double
        let decoded, submitted, replaced: Int
        let submissionFps: Double
        let intervalP50Ms, intervalP95Ms, intervalP99Ms: Double?
        let longestGapMs: Double
        let stalls100, stalls250: Int
        let stalledMs: Double
        let cursorSamples, correctionSamples: Int
        let cursorP95Ms, correctionP95Px: Double?
        let patchSamples: Int
        let patchPsnrDb: Double?
        let unexpectedEnd: String?
        let cpuPercent: Double?
        let peakRSSBytes: Int?
        let reference: BenchmarkReference.Summary?
    }

    static func run(_ service: LiveConnectionService, route: ConnectionRoute, directory: URL) async throws {
        let profile = try JSONDecoder().decode(Profile.self,
                                               from: Data(contentsOf: directory.appending(component: "profile.json")))
        let limit = try #require(sampleLimit(durationMs: profile.durationMs))
        let trace = ConnectionTrace()
        let id = trace.begin()
        trace.dialing(route)
        let ends = Reports<SessionEnd>()
        let start = ContinuousClock.now
        let connected = try await SessionLog.$attemptID.withValue(id) {
            try await service.connect(route, picture: PictureSettings(resolution: .fullHD, bitrate: .manual(mbps: 5)),
                                      ended: ends.report)
        }
        let startup = start.duration(to: .now) / .milliseconds(1)
        trace.record(.connected)
        var closed = false
        defer { if !closed { connected.disconnect() } }
        let session = try #require(connected as? LiveDesktopSession)
        try #require(session.pictureSize == CGSize(width: 1920, height: 1080) && session.takesInput)
        let direct = try #require(session.pictures as? any CursorPictures)
        let desktop = DesktopBackdrop(desktop: DesktopDisplay(session), isOpen: true, macName: "Test desktop")
        let (window, screen) = try window(showing: desktop, size: CGSize(width: 800, height: 450))
        defer { window.isHidden = true }
        let pointing = DesktopPointing()
        let glyph = DesktopCursorView()
        // One coordinate unit equals one logical host pixel in this fixture.
        pointing.cursorView = glyph
        pointing.send = { session.send($0) }
        pointing.show(picture: session.pictureSize, in: session.pictureSize, mode: .trackpad)
        pointing.follow(session.pictures)
        defer { pointing.close() }
        try await until {
            guard let pacer = screen.view.pictureHost?.diagnosticPacer else { return false }
            return pacer.diagnosticCounts.decoded >= 10 && !glyph.isHidden
        }
        let view = try #require(screen.view.pictureHost)
        let pacer = try #require(view.diagnosticPacer)
        let layer = try #require(view.subviews.first as? PictureLayerView)
        let renderer = layer.displayLayer.sampleBufferRenderer

        // Make the impairment schedule relative to playback rather than
        // Xcode launch, invitation exchange or decoder warmup.
        try Data().write(to: directory.appending(component: "measuring"), options: .withoutOverwriting)
        let armDeadline = ContinuousClock.now + .seconds(2)
        while !FileManager.default.fileExists(atPath: directory.appending(component: "armed").path) {
            guard ContinuousClock.now < armDeadline else { throw NeverHappened() }
            try await Task.sleep(for: .milliseconds(2))
        }
        let counters = pacer.diagnosticCounts
        let usage = Self.usage()
        var timings = [Double]()
        var corrections = [Double]()
        var patches = BenchmarkPatch()
        let times = OSAllocatedUnfairLock(initialState: [Double]())
        times.withLock { $0.reserveCapacity(limit) }
        let reference = profile.workload == "reference-v2"
            ? OSAllocatedUnfairLock(initialState: BenchmarkReference(limit: limit)) : nil
        let began = ContinuousClock.now
        let deadline = began + .milliseconds(profile.durationMs)
        pacer.observeSubmissions { pixels in
            let ms = began.duration(to: .now) / .milliseconds(1)
            times.withLock { if $0.count <= limit { $0.append(ms) } }
            reference?.withLockUnchecked { $0.sample(pixels) }
        }
        direct.cursor.observeCorrection = { if corrections.count <= limit { corrections.append($0) } }
        defer {
            pacer.observeSubmissions(nil)
            direct.cursor.observeCorrection = nil
        }

        // A continuous triangular stroke at 60 samples/s past the tap
        // guard. Only moves that changed the glyph qualify for latency.
        let uptime = ProcessInfo.processInfo.systemUptime
        pointing.touchesBegan([(1, CGPoint(x: 300, y: 300))], time: uptime)
        var tick = 0
        while ContinuousClock.now < deadline && ends.count == 0 {
            let previous = glyph.frame.origin
            let x = 312 + 2 * (60 - abs(tick % 120 - 60))
            let before = ContinuousClock.now
            pointing.touchesMoved([1: CGPoint(x: x, y: 300)], time: uptime + Double(tick + 1) / 60)
            let elapsed = before.duration(to: .now) / .milliseconds(1)
            if !glyph.isHidden && glyph.frame.origin != previous { timings.append(elapsed) }
            if tick % 15 == 0, let pixels = renderer.displayedPixelBuffer() { patches.sample(pixels) }
            tick += 1
            try await Task.sleep(until: min(deadline, began + .nanoseconds(tick * 1_000_000_000 / 60)),
                                 clock: .continuous)
        }
        pacer.observeSubmissions(nil)
        direct.cursor.observeCorrection = nil
        let duration = began.duration(to: .now) / .milliseconds(1)
        let final = Self.usage()
        let counts = pacer.diagnosticCounts
        let submissions = times.withLock { $0 }
        try #require(submissions.count <= limit && corrections.count <= limit)
        let detail = reference?.withLock { $0.summary }
        if let detail { try #require(detail.ticks.count == submissions.count) }
        let pacing = BenchmarkPacing(submitted: submissions, durationMs: duration)
        var failure: String?
        if ends.count > 0 {
            failure = String(describing: try await ends.next())
            trace.record(.sessionEnded)
        }
        let result = Result(
            scenario: profile.scenario, seed: profile.seed, attemptID: id, durationMs: duration, startupMs: startup,
            decoded: counts.decoded - counters.decoded, submitted: submissions.count,
            replaced: counts.replaced - counters.replaced, submissionFps: Double(submissions.count) * 1000 / duration,
            intervalP50Ms: pacing.intervals.percentile(50), intervalP95Ms: pacing.intervals.percentile(95),
            intervalP99Ms: pacing.intervals.percentile(99), longestGapMs: pacing.longestGapMs,
            stalls100: pacing.stalls100, stalls250: pacing.stalls250, stalledMs: pacing.stalledMs,
            cursorSamples: timings.count, correctionSamples: corrections.count,
            cursorP95Ms: timings.percentile(95), correctionP95Px: corrections.percentile(95),
            patchSamples: patches.samples, patchPsnrDb: patches.psnr, unexpectedEnd: failure,
            cpuPercent: usage.flatMap { initial in final.map { ($0.cpuMs - initial.cpuMs) * 100 / duration } },
            peakRSSBytes: final?.rss, reference: detail)
        try JSONEncoder().encode(result).write(to: directory.appending(component: "client.json"), options: .atomic)
        connected.disconnect()
        closed = true
        // The link queue ends asynchronously. Wait for this exact attempt
        // to be on disk before XCTest can terminate the simulator process.
        struct Ending: Decodable { let attemptID: UUID? }
        let caches = try #require(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)
        let log = caches.appending(component: "Daylight-session-diagnostics.json")
        let flush = ContinuousClock.now + .seconds(3)
        while ContinuousClock.now < flush {
            if let bytes = try? Data(contentsOf: log),
               let entries = try? JSONDecoder().decode([Ending].self, from: bytes),
               entries.contains(where: { $0.attemptID == id }) { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("Receiver diagnostics did not finish for the benchmark attempt")
    }

    private static func usage() -> (cpuMs: Double, rss: Int)? {
        var info = rusage()
        guard getrusage(RUSAGE_SELF, &info) == 0 else { return nil }
        func ms(_ t: timeval) -> Double { Double(t.tv_sec) * 1000 + Double(t.tv_usec) / 1000 }
        return (ms(info.ru_utime) + ms(info.ru_stime), Int(info.ru_maxrss))
    }
}

private extension Array where Element == Double {
    func percentile(_ p: Int) -> Double? {
        isEmpty ? nil : sorted()[(count * p + 99) / 100 - 1]
    }
}

struct BenchmarkPacing {
    let intervals: [Double]
    let longestGapMs, stalledMs: Double
    let stalls100, stalls250: Int

    init(submitted: [Double], durationMs: Double) {
        intervals = zip(submitted.dropFirst(), submitted).map { $0 - $1 }
        // The gaps across the measurement boundaries are censored. They
        // still count toward freezes, never toward frame interval quantiles.
        let gaps = submitted.isEmpty ? [durationMs] : intervals + [submitted.first ?? 0, durationMs - (submitted.last ?? 0)]
        longestGapMs = gaps.max() ?? 0
        stalls100 = gaps.filter { $0 > 100 }.count
        stalls250 = gaps.filter { $0 > 250 }.count
        stalledMs = gaps.reduce(0) { $0 + max(0, $1 - 100) }
    }
}

/// Compare the fixed eight grayscale tiles of the benchmark source in
/// video-range luma. This is not PSNR of the whole desktop.
struct BenchmarkPatch {
    private(set) var samples = 0
    private var squaredError = 0.0
    private static let reference = [24, 52, 80, 108, 136, 164, 192, 220]
    var psnr: Double? {
        guard samples > 0 else { return nil }
        let mse = squaredError / Double(samples * 8 * 64 * 64)
        return min(100, 10 * log10(219 * 219 / max(1e-12, mse)))
    }

    mutating func sample(_ pixels: CVPixelBuffer) {
        let format = CVPixelBufferGetPixelFormatType(pixels)
        let full = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        guard full || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferGetWidthOfPlane(pixels, 0) >= 544,
              CVPixelBufferGetHeightOfPlane(pixels, 0) >= 88,
              CVPixelBufferLockBaseAddress(pixels, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return }
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0)
        var error = 0.0
        for y in 24..<88 {
            let row = base.assumingMemoryBound(to: UInt8.self).advanced(by: y * stride + 32)
            for x in 0..<512 {
                let y = Double(row[x])
                let delta = (full ? y * 219 / 255 + 16 : y) - Double(Self.reference[x / 64])
                error += delta * delta
            }
        }
        samples += 1
        squaredError += error
    }
}
#endif
