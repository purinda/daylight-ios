#if DAYLIGHT_REFERENCE_STREAM && !DAYLIGHT_SESSION_DIAGNOSTICS
#error("DAYLIGHT_REFERENCE_STREAM requires DAYLIGHT_SESSION_DIAGNOSTICS")
#endif

#if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
import CoreVideo
import DaylightDirect
import Foundation
import os
import UIKit

/// Only the opted-in device app installs this observer. The app still
/// selects a route and authenticates the host through its normal services.
@MainActor
final class DeviceBenchmark {
    @TaskLocal nonisolated static var active: DeviceBenchmark?
    nonisolated static let picture = PictureSettings(resolution: .fullHD, bitrate: .manual(mbps: 5))
    nonisolated static let request = LaunchRequest(width: picture.resolution.width, height: picture.resolution.height,
                                                  frameRate: 60, allowsHEVC: true, audio: true,
                                                  startBitrate: picture.kilobits, maximumBitrate: picture.kilobits,
                                                  sharing: [])

    enum Outcome: String, Encodable {
        case completed, shortRun, stopped, disconnected, failed, cancelled, background, interrupted, overflow
    }

    private struct Report: Encodable {
        let schema = 1
        let workload = "reference-v2"
        let role = "client"
        let attemptID: UUID
        var path = "unavailable"
        var network: String?
        var audio: Bool?
        var startedMs: Int64
        var durationMs = 0.0
        var startupMs: Double?
        var outcome = Outcome.interrupted
        var reason: String?
        let width = picture.resolution.width
        let height = picture.resolution.height
        let codec = "hevc"
        let fps = 60
        let maximumKbps = picture.kilobits
        var submitted = 0
        var decoded = 0
        var replaced = 0
        var submissionFps = 0.0
        var intervalP50Ms, intervalP95Ms, intervalP99Ms: Double?
        var longestGapMs = 0.0
        var stalls100 = 0
        var stalls250 = 0
        var stalledMs = 0.0
        var reference: BenchmarkReference.Summary?
    }

    /// Allow two samples per source frame. Flag overflow instead of
    /// silently truncating the end of a run.
    private struct Samples: Sendable {
        static let limit = 150 * 120 + 120
        var times = [Double]()
        let reference = BenchmarkSampler(limit: limit)
        var overflow = false

        init() { times.reserveCapacity(Self.limit) }

        mutating func submit(_ pixels: CVPixelBuffer, at ms: Double) {
            guard times.count < Self.limit else { overflow = true; return }
            times.append(ms)
            reference.submit(pixels, index: times.count - 1)
        }
    }

    private let directory: URL
    private let duration: Duration
    private let disconnect: @MainActor () -> Void
    private let keepAwake: Bool
    private var restoreIdleTimer: Bool?
    private var report: Report?
    private var started: ContinuousClock.Instant?
    private var timer: Task<Void, Never>?
    private var samples: OSAllocatedUnfairLock<Samples>?
    private var pacer: PicturePacer?

    init(directory: URL = URL.cachesDirectory.appending(component: "DaylightBenchmarks"),
         duration: Duration = .seconds(150), keepAwake: Bool = false,
         disconnect: @escaping @MainActor () -> Void = {}) {
        self.directory = directory
        self.duration = duration
        self.keepAwake = keepAwake
        self.disconnect = disconnect
    }

    func negotiated(audio: Bool, for id: UUID?) {
        guard id == report?.attemptID else { return }
        report?.audio = audio
    }

    func record(_ event: ConnectionEvent) {
        if event.kind == .attempt {
            finish(.interrupted)
            report = Report(attemptID: event.attemptID, startedMs: event.timeMs)
            return
        }
        guard event.attemptID == report?.attemptID else { return }
        switch event.kind {
        case .local, .internet:
            report?.path = event.kind == .local ? "lan" : "internet"
            // An abrupt process exit leaves an incomplete attempt, never
            // a successful one. Subsequent writes replace this same file.
            if let report { save(report) }
        case .wifi, .cellular, .ethernet, .offline, .otherPath:
            if started == nil || report?.network == nil { report?.network = event.kind.rawValue }
        case .connected:
            guard started == nil, let attempt = report else { return }
            report?.startupMs = Double(event.timeMs - attempt.startedMs)
            report?.startedMs = event.timeMs
            if let report { save(report) }
            if keepAwake {
                restoreIdleTimer = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
            }
            samples = OSAllocatedUnfairLock(initialState: Samples())
            let start = ContinuousClock.now
            started = start
            timer = Task { [weak self, duration] in
                do { try await Task.sleep(until: start + duration, clock: .continuous) } catch { return }
                guard !Task.isCancelled, let self, self.report?.attemptID == attempt.attemptID else { return }
                finish(duration == .seconds(150) ? .completed : .shortRun)
                disconnect()
            }
        case .alertQueued:
            finish(started == nil ? .failed : .disconnected, reason: event.reason)
        case .backgroundStop: finish(.background)
        case .toolbarStop: finish(.stopped)
        case .localNetworkDenied: finish(.failed, reason: "localNetworkDenied")
        case .cancelConnecting: finish(.cancelled)
        default: break
        }
    }

    /// Attach before PicturePacer.start, including its first synchronous
    /// refresh. A late view of a previous desktop cannot claim a new run.
    func attach(_ next: PicturePacer, attemptID: UUID) {
        guard attemptID == report?.attemptID, let started, let samples else { return }
        detach()
        pacer = next
        next.observeSubmissions { pixels in
            let ms = started.duration(to: .now) / .milliseconds(1)
            samples.withLockUnchecked { $0.submit(pixels, at: ms) }
        }
    }

    private func detach() {
        guard let pacer else { return }
        pacer.observeSubmissions(nil)
        let counts = pacer.diagnosticCounts
        report?.decoded += counts.decoded
        report?.replaced += counts.replaced
        self.pacer = nil
    }

    func finish(_ outcome: Outcome, reason: String? = nil) {
        guard report != nil else { return }
        timer?.cancel()
        timer = nil
        if let restoreIdleTimer {
            UIApplication.shared.isIdleTimerDisabled = restoreIdleTimer
            self.restoreIdleTimer = nil
        }
        detach()
        guard var result = report else { return }
        report = nil
        result.outcome = outcome
        result.reason = reason
        if let started, let samples {
            let ms = started.duration(to: .now) / .milliseconds(1)
            let data = samples.withLock { $0 }
            let pacing = BenchmarkPacing(submitted: data.times, durationMs: ms)
            result.durationMs = ms
            result.submitted = data.times.count
            result.submissionFps = ms > 0 ? Double(data.times.count) * 1000 / ms : 0
            result.intervalP50Ms = pacing.intervals.percentile(50)
            result.intervalP95Ms = pacing.intervals.percentile(95)
            result.intervalP99Ms = pacing.intervals.percentile(99)
            result.longestGapMs = pacing.longestGapMs
            result.stalls100 = pacing.stalls100
            result.stalls250 = pacing.stalls250
            result.stalledMs = pacing.stalledMs
            result.reference = data.reference.finish(count: data.times.count)
            if data.overflow { result.outcome = .overflow }
        }
        self.started = nil
        self.samples = nil
        save(result)
    }

    private func save(_ result: Report) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appending(component: result.attemptID.uuidString + ".json")
            let data = try JSONEncoder().encode(result)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            Logger(subsystem: "org.nerdstorm.daylight.ios", category: "benchmark")
                .error("Could not write the local benchmark report.")
        }
    }
}

/// The pictures carry the identity of the attempt that opened them,
/// independently of the current view or a subsequent reconnect.
protocol BenchmarkPictures: DesktopPictures {
    @MainActor func observe(_ pacer: PicturePacer)
}
#endif
